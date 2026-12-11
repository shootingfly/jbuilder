require "./spec_helper"

private def compile_invalid(name : String) : String
  output = IO::Memory.new
  result = Process.run("crystal", ["build", "--no-codegen", "--no-color", "spec/openapi_invalid/#{name}/check.cr"], output: output, error: output)
  result.success?.should be_false
  output.to_s
end

private def documented(path : String) : Jbuilder::OpenAPI::Template
  Jbuilder.openapi_templates("spec/partial_views").find { |template| template.path == path }.not_nil!
end

describe Jbuilder::OpenAPI do
  it "removes the openapi block from the rendering code" do
    io = IO::Memory.new
    Jbuilder.embed("spec/partial_views/documented/show.jbuilder", io)
    io.to_s.should eq(%({"id":1,"title":"Hello","score":9,"author":{"id":2,"name":"Tom"},"tags":["a"],"meta":{"a":1}}))
  end

  it "exports every template with its locals, written keys and rendered partials" do
    templates = Jbuilder.openapi_templates("spec/partial_views")
    templates.map(&.path).should contain("root")
    show = documented("documented/show")
    show.file.should eq("spec/partial_views/documented/show.jbuilder")
    show.locals.should be_nil
    show.keys.should eq(%w(id title score author tags meta))
    show.partials.should eq(["documented/user"])
    documented("documented/user").locals.should eq(["user"])
    documented("root").declaration.should be_nil
  end

  it "exports declared fields with types, literal options, nested items and lines" do
    declaration = documented("documented/show").declaration.not_nil!
    declaration.line.should eq(5)
    id, title, author, tags, items, untyped = declaration.items.map(&.as(Jbuilder::OpenAPI::Field))
    id.name.should eq("id")
    id.type.should eq("Int64")
    id.options.should be_empty
    title.line.should eq(7)
    title.options["desc"].as_s.should eq("Title")
    title.options["nullable"].as_bool.should be_false
    title.options["enum"].as_h.transform_values(&.as_s).should eq({"hello" => "Greeting", "bye" => "Farewell"})
    author.type.should eq("Object")
    author.items.should eq([Jbuilder::OpenAPI::Partial.new("documented/user", 10)])
    tags.type.should eq("Array(String)")
    tags.options["eg"].as_a.map(&.as_s).should eq(["a", "b"])
    tags.options["ext"]["x-rank"].as_f.should eq(1.5)
    tags.options["ext"]["x-none"].raw.should be_nil
    tags.options["ext"]["x-big"].as_i64.should eq(1000)
    items.items.first.should eq(Jbuilder::OpenAPI::Partial.new("documented/user", 14))
    items.items.last.as(Jbuilder::OpenAPI::Field).type.should eq("JSON::Any")
    untyped.type.should be_nil
  end

  it "renders partials that declare their structure" do
    io = IO::Memory.new
    Jbuilder.embed("spec/partial_views/documented/show.jbuilder", io, "spec/dummy/views/layouts/application.jbuilder")
    io.to_s.should contain(%("data":{"id":1))
  end

  {
    "nested"  => "openapi do ... end must be at the top level of the template",
    "twice"   => "a template may have only one openapi block",
    "literal" => "openapi option values must be literals",
    "items"   => "openapi blocks only contain field and partial declarations",
  }.each do |name, message|
    it "rejects #{name} declarations with a location" do
      diagnostics = compile_invalid(name)
      diagnostics.should contain(message)
      diagnostics.should contain("spec/openapi_invalid/#{name}/template.jbuilder:")
    end
  end
end
