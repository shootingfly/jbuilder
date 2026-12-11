require "json"

class Jbuilder
  # Template declarations for documentation tools. A template may end with one top-level
  # `openapi do ... end` block that declares its public structure:
  #
  # ```
  # json.id post.id
  # json.author do |json|
  #   json.partial! "users/partials/user", user: post.author
  # end
  #
  # openapi do
  #   field :id, Int64
  #   field :author, Object, desc: "Author" do
  #     partial "users/partials/user"
  #   end
  # end
  # ```
  #
  # The template compiler removes the block from the rendering code, so it costs nothing
  # at runtime. `Jbuilder.openapi_templates(root)` exports every template under a root
  # with its declaration; only programs that call it compile these values. Jbuilder does
  # not interpret field types or options: the documentation tool does.
  module OpenAPI
    alias Item = Field | Partial

    # `field :name, Type, option: literal` with an optional block of nested items.
    class Field
      getter name : String
      # The type as written, such as `String`, `Array(String)` or `Object`; nil when omitted.
      getter type : String?
      # Literal option values converted to JSON values; symbols become strings.
      getter options : Hash(String, JSON::Any)
      getter items : Array(Item)
      getter line : Int32

      def initialize(@name : String, @type : String?, @options : Hash(String, JSON::Any),
                     @items : Array(Item), @line : Int32)
      end
    end

    # `partial "path"`: the structure declared by another template.
    struct Partial
      getter path : String
      getter line : Int32

      def initialize(@path : String, @line : Int32)
      end
    end

    # The block's items, and the line it starts on.
    struct Declaration
      getter items : Array(Item)
      getter line : Int32

      def initialize(@items : Array(Item), @line : Int32)
      end
    end

    struct Template
      # Path relative to the template root, without the extension, as used by `partial!`.
      getter path : String
      getter file : String
      # Named locals from the `# locals:` header; nil for templates that are not partials.
      getter locals : Array(String)?
      # Field names the rendering code writes, in order of first appearance, at any depth.
      getter keys : Array(String)
      # Partials the rendering code renders with `json.partial!`.
      getter partials : Array(String)
      # Nil when the template has no `openapi` block.
      getter declaration : Declaration?

      def initialize(@path : String, @file : String, @locals : Array(String)?, @keys : Array(String),
                     @partials : Array(String), @declaration : Declaration?)
      end
    end
  end
end
