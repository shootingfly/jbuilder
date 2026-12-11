# Build-time compiler. Generated templates have no filesystem or parser dependency at runtime.
require "compiler/crystal/syntax"
require "compiler/crystal/syntax/transformer"
require "digest/sha256"

# Finds the template's top-level `openapi do ... end` block and blanks it out of the
# source, keeping line numbers. Nested or repeated blocks are compile errors.
private module OpenAPIBlock
  class Finder < Crystal::Visitor
    getter calls = [] of Crystal::Call

    def visit(node : Crystal::Call)
      @calls << node if OpenAPIBlock.block?(node)
      true
    end

    def visit(node : Crystal::ASTNode)
      true
    end
  end

  def self.block?(node : Crystal::Call) : Bool
    node.name == "openapi" && node.obj.nil? && !node.block.nil?
  end

  def self.parse(source : String, filename : String, locals : Array(String)) : Crystal::ASTNode
    parser = Crystal::Parser.new(source, nil, [(locals + ["json"]).to_set])
    parser.filename = filename unless filename.empty?
    parser.parse
  end

  def self.top_level(node : Crystal::ASTNode) : Array(Crystal::ASTNode)
    node.is_a?(Crystal::Expressions) ? node.expressions : [node]
  end

  # Returns the source without the block, the parsed template and the block itself.
  def self.strip(source : String, filename : String, locals : Array(String)) : {String, Crystal::ASTNode, Crystal::Call?}
    node = parse(source, filename, locals)
    blocks = top_level(node).compact_map { |expression| expression.as?(Crystal::Call).try { |call| call if block?(call) } }
    finder = Finder.new
    node.accept(finder)
    if nested = finder.calls.find { |call| !blocks.any?(&.same?(call)) }
      raise "#{location(filename, nested)}: openapi do ... end must be at the top level of the template"
    end
    if blocks.size > 1
      raise "#{location(filename, blocks[1])}: a template may have only one openapi block"
    end
    block = blocks.first?
    return {source, node, nil} unless block
    start = block.location.not_nil!
    finish = block.end_location.not_nil!
    lines = source.lines(chomp: false)
    head = lines[start.line_number - 1][0, start.column_number - 1]
    tail = lines[finish.line_number - 1][finish.column_number..]
    blank = head + "\n" * (finish.line_number - start.line_number) + tail
    stripped = lines[0, start.line_number - 1].join + blank + lines[finish.line_number..].join
    {stripped, node, block}
  end

  def self.location(filename : String, node : Crystal::ASTNode) : String
    "#{filename}:#{node.location.try(&.line_number)}"
  end
end

# Exports templates and their `openapi` declarations as Crystal code that builds
# `Jbuilder::OpenAPI::Template` values.
private class OpenAPIExport < Crystal::Visitor
  @keys = [] of String
  @partials = [] of String

  def initialize(@filename : String)
  end

  def template(path : String, locals : Array(String)?, source : String) : String
    _, node, block = OpenAPIBlock.strip(source, @filename, locals || [] of String)
    OpenAPIBlock.top_level(node).each { |expression| expression.accept(self) unless block && expression.same?(block) }
    declaration = if block
                    "::Jbuilder::OpenAPI::Declaration.new(#{items(block.block.not_nil!.body)}, #{line(block)})"
                  else
                    "nil"
                  end
    "::Jbuilder::OpenAPI::Template.new(#{path.inspect}, #{@filename.inspect}, #{locals ? locals.inspect + " of String" : "nil"}, " \
    "#{@keys.uniq.inspect} of String, #{@partials.uniq.inspect} of String, #{declaration})"
  end

  def visit(node : Crystal::Call)
    if json?(node.obj)
      name = node.name
      literal = node.args.first?.as?(Crystal::StringLiteral)
      if name == "partial!"
        @partials << literal.value.sub(/\.jbuilder\z/, "") if literal
      elsif {"set!", "array!", "hash!"}.includes?(name)
        @keys << literal.value if literal
      elsif !name.ends_with?('!')
        @keys << name
      end
    end
    true
  end

  def visit(node : Crystal::ASTNode)
    true
  end

  private def json?(node : Crystal::ASTNode?) : Bool
    case node
    when Crystal::Var  then node.name == "json"
    when Crystal::Call then node.name == "json" && node.obj.nil? && node.args.empty?
    else                    false
    end
  end

  private def items(body : Crystal::ASTNode) : String
    statements = body.is_a?(Crystal::Nop) ? [] of Crystal::ASTNode : OpenAPIBlock.top_level(body)
    "[" + statements.map { |statement| item(statement) }.join(", ") + "] of ::Jbuilder::OpenAPI::Item"
  end

  private def item(node : Crystal::ASTNode) : String
    call = node.as?(Crystal::Call)
    unless call && call.obj.nil? && {"field", "partial"}.includes?(call.name)
      fail node, "openapi blocks only contain field and partial declarations"
    end
    if call.name == "partial"
      path = call.args.first?.as?(Crystal::StringLiteral)
      unless path && call.args.size == 1 && call.named_args.nil? && call.block.nil?
        fail call, %(partial takes one literal template path, such as partial "users/partials/user")
      end
      return "::Jbuilder::OpenAPI::Partial.new(#{path.value.sub(/\.jbuilder\z/, "").inspect}, #{line(call)})"
    end
    name = call.args.first?.as?(Crystal::SymbolLiteral)
    fail call, "field names must be symbols, such as field :title, String" unless name
    fail call, "field takes a name and a type" if call.args.size > 2
    type = call.args[1]?
    if type && !type.is_a?(Crystal::Path) && !type.is_a?(Crystal::Generic)
      fail type, "field types must be type names, such as String or Array(String)"
    end
    options = (call.named_args || [] of Crystal::NamedArgument).map do |option|
      "#{option.name.inspect} => #{literal(option.value)}"
    end
    nested = call.block.try { |block| items(block.body) } || "[] of ::Jbuilder::OpenAPI::Item"
    "::Jbuilder::OpenAPI::Field.new(#{name.value.inspect}, #{type ? type.to_s.inspect : "nil"}, " \
    "{#{options.join(", ")}} of String => JSON::Any, #{nested}, #{line(call)})"
  end

  private def literal(node : Crystal::ASTNode) : String
    case node
    when Crystal::StringLiteral then "JSON::Any.new(#{node.value.inspect})"
    when Crystal::SymbolLiteral then "JSON::Any.new(#{node.value.inspect})"
    when Crystal::BoolLiteral   then "JSON::Any.new(#{node.value})"
    when Crystal::NilLiteral    then "JSON::Any.new(nil)"
    when Crystal::NumberLiteral
      if node.kind.float?
        "JSON::Any.new(#{node.value.to_f64}_f64)"
      else
        "JSON::Any.new(#{node.value.to_i64(prefix: true, underscore: true)}_i64)"
      end
    when Crystal::ArrayLiteral
      "JSON::Any.new([#{node.elements.map { |element| literal(element) }.join(", ")}] of JSON::Any)"
    when Crystal::HashLiteral
      pairs = node.entries.map { |entry| "#{key(entry.key)} => #{literal(entry.value)}" }
      "JSON::Any.new({#{pairs.join(", ")}} of String => JSON::Any)"
    when Crystal::NamedTupleLiteral
      pairs = node.entries.map { |entry| "#{entry.key.inspect} => #{literal(entry.value)}" }
      "JSON::Any.new({#{pairs.join(", ")}} of String => JSON::Any)"
    else
      fail node, "openapi option values must be literals (strings, numbers, booleans, nil, arrays or hashes)"
    end
  end

  private def key(node : Crystal::ASTNode) : String
    case node
    when Crystal::StringLiteral, Crystal::SymbolLiteral then node.value.inspect
    else                                                     fail node, "openapi hash keys must be string or symbol literals"
    end
  end

  private def line(node : Crystal::ASTNode) : Int32
    node.location.try(&.line_number) || 0
  end

  private def fail(node : Crystal::ASTNode, message : String) : NoReturn
    raise "#{OpenAPIBlock.location(@filename, node)}: #{message}"
  end
end

private class PartialTemplates < Crystal::Transformer
  getter templates = {} of String => Tuple(String, Array(String))

  def initialize(@root : String)
    return if root.empty?
    Dir.glob(File.join(root, "**/*.jbuilder")).sort.each do |file|
      source = File.read(file)
      next unless header = source.lines.first?.try(&.match(/\A# locals:\s*(.*?)\s*\z/))
      names = header[1].split(',').map(&.strip).reject(&.empty?)
      unless names.uniq.size == names.size && names.all? { |name| /\A[a-z_][a-z0-9_]*\z/.matches?(name) && name != "json" }
        raise "Invalid partial locals in #{file}"
      end
      key = Path[file].relative_to(root).to_s.sub(/\.jbuilder\z/, "")
      @templates[key] = {file, names}
    end
  end

  def method_name(key : String) : String
    "__jbuilder_partial_" + key.gsub(/[^a-zA-Z0-9_]/, "_") + "_" + Digest::SHA256.hexdigest(key)[0, 8]
  end

  def transform(node : Crystal::Call) : Crystal::ASTNode
    node = super.as(Crystal::Call)
    return node unless node.name == "partial!"
    literal = node.args.first?.as?(Crystal::StringLiteral)
    unless literal && node.args.size == 1 && node.obj && !node.block && !node.block_arg
      raise "partial! requires a literal template path and named locals"
    end
    key = literal.value.sub(/\.jbuilder\z/, "")
    template = @templates[key]? || raise "Unknown partial #{key.inspect}; register it with Jbuilder.templates and declare # locals:"
    supplied = (node.named_args || [] of Crystal::NamedArgument).map(&.name)
    expected = template[1]
    unless supplied.sort == expected.sort
      missing = expected - supplied
      extra = supplied - expected
      raise "Invalid locals for #{key.inspect}: missing #{missing}, unexpected #{extra}"
    end
    node.name = method_name(key)
    node.args.clear
    node
  end

  # Every template under the root: path, file and the locals of partials.
  def files : Array(Tuple(String, String, Array(String)?))
    return [] of Tuple(String, String, Array(String)?) if @root.empty?
    Dir.glob(File.join(@root, "**/*.jbuilder")).sort.map do |file|
      key = Path[file].relative_to(@root).to_s.sub(/\.jbuilder\z/, "")
      {key, file, @templates[key]?.try(&.[1])}
    end
  end

  def compile(source : String, filename : String, locals = [] of String) : String
    parser = Crystal::Parser.new(source, nil, [(locals + ["json"]).to_set])
    parser.filename = filename unless filename.empty?
    parser.parse.transform(self).to_s
  end
end

begin
  mode, root = ARGV[0], ARGV[1]
  compiler = PartialTemplates.new(root)
  if mode == "partials"
    puts "class ::Jbuilder"
    puts "TEMPLATE_ROOT = #{root.inspect}"
    compiler.templates.each do |key, (file, names)|
      params = names.empty? ? "" : "*, " + names.join(", ")
      puts "def #{compiler.method_name(key)}(#{params}) : self"
      puts "json = self"
      source, _, _ = OpenAPIBlock.strip(File.read(file), File.expand_path(file), names)
      puts compiler.compile(source, File.expand_path(file), names)
      puts "self\nend"
    end
    puts "end"
  elsif mode == "embed"
    source, _, _ = OpenAPIBlock.strip(File.read(ARGV[2]), ARGV[2], [] of String)
    layout = ARGV[3]
    program = if layout.empty?
                "Jbuilder.new do |json|\n#{source}\nend"
              else
                File.read(layout).gsub("yield_content", source)
              end
    puts compiler.compile(program, ARGV[4])
  elsif mode == "openapi"
    templates = compiler.files.map do |key, file, locals|
      OpenAPIExport.new(file).template(key, locals, File.read(file))
    end
    puts "[#{templates.join(",\n")}] of ::Jbuilder::OpenAPI::Template"
  else
    raise "Unknown template compiler mode: #{mode}"
  end
rescue error
  STDERR.puts(error.message)
  exit 1
end
