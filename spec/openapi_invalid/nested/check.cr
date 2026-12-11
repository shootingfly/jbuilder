require "../../../src/jbuilder"
io = IO::Memory.new
Jbuilder.embed("spec/openapi_invalid/nested/template.jbuilder", io)
