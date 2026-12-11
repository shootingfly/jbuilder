require "../../../src/jbuilder"
io = IO::Memory.new
Jbuilder.embed("spec/openapi_invalid/twice/template.jbuilder", io)
