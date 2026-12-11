class Jbuilder
  # Registers partial templates whose first line declares their named locals.
  macro templates(root)
    {{ run("./template_compiler.cr", "partials", root) }}
  end

  # Every template under the root with its `openapi` declaration, for documentation
  # tools. See `Jbuilder::OpenAPI`.
  macro openapi_templates(root)
    {{ run("./template_compiler.cr", "openapi", root) }}
  end

  macro embed(filename, io_name, layout_file = nil)
    {% root = ::Jbuilder.resolve.has_constant?("TEMPLATE_ROOT") ? ::Jbuilder.resolve.constant("TEMPLATE_ROOT") : "" %}
    {{ io_name.id }} << ({{ run("./template_compiler.cr", "embed", root, filename, layout_file || "", filename.filename || "") }}).to_json
    {{ io_name.id }}
  end
end
