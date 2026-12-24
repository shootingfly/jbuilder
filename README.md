# Jbuilder

[![Crystal CI](https://github.com/shootingfly/jbuilder/actions/workflows/crystal.yml/badge.svg?branch=main)](https://github.com/shootingfly/jbuilder/actions/workflows/crystal.yml)
[![Latest release](https://img.shields.io/github/v/release/shootingfly/jbuilder)](https://github.com/shootingfly/jbuilder/releases)
[![Crystal](https://img.shields.io/badge/crystal-%3E%3D%201.4-black?logo=crystal)](https://crystal-lang.org)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

Write JSON the way it looks, in Crystal. Build it in your code or in `.jbuilder` template files, which are compiled into your program. Inspired by [jbuilder](https://github.com/rails/jbuilder) for Rails.

```crystal
Jbuilder.new do |json|
  json.id 1
  json.title "Hello"
  json.author do |json|
    json.name "Ada"
  end
  json.array!("comments", ["Nice", "Thanks"]) do |json, body|
    json.body body
  end
end.to_json
```

```json
{"id":1,"title":"Hello","author":{"name":"Ada"},"comments":[{"body":"Nice"},{"body":"Thanks"}]}
```

- [Install](#install)
- [Build JSON](#build-json)
- [Template files](#template-files)
- [Layouts](#layouts)
- [Partials](#partials)
- [Describe the structure](#describe-the-structure)

## Install

Add this to `shard.yml` and run `shards install`:

```yaml
dependencies:
  jbuilder:
    github: shootingfly/jbuilder
    version: ~> 1.2.0
```

```crystal
require "jbuilder"
```

[Runcobo](https://github.com/runcobo/runcobo) apps have it already. See its [guide to views](https://runcobo.github.io/runcobo/guide/views).

## Build JSON

| | Result |
| --- | --- |
| `json.title "Hello"` | `"title":"Hello"` |
| `json.author do \|json\| ... end` | `"author":{...}` |
| `json.tags ["a", "b"]` | `"tags":["a","b"]` |
| `json.array!("posts", posts) do \|json, post\| ... end` | `"posts":[{...},{...}]`, an object for each item |
| `json.array!("ids", ids)` | `"ids":[1,2]` |
| `json.hash!("meta", {"page" => 1})` | `"meta":{"page":1}` |
| `json.set!("created-at", "today")` | `"created-at":"today"`, for names that aren't valid in Crystal |
| `json.merge!({"id" => 2})` | Adds the fields to the current object, replacing those with the same name |

Values can be strings, numbers, booleans, `nil`, `Time` and `JSON::Any`, and arrays, tuples, hashes and named tuples of them, at any depth. Containers are copied, so changing one later doesn't change the JSON.

The outermost JSON is always an object, never an array. To return a list, give it a name: `json.array!("posts", posts)` makes `{"posts":[...]}`.

## Template files

A template is what you'd write inside the block:

```crystal
# src/views/posts/show.jbuilder
json.id post[:id]
json.title post[:title]
```

`Jbuilder.embed` renders it to an `IO`, such as a response. The template sees the local variables around the call:

```crystal
require "http/server"
require "jbuilder"

server = HTTP::Server.new do |context|
  post = {id: 1, title: "Hello"}
  context.response.content_type = "application/json"
  Jbuilder.embed "src/views/posts/show.jbuilder", context.response
end
```

```json
{"id":1,"title":"Hello"}
```

Paths start at the folder you compile in. Templates become part of the program, so you don't need the files on the server.

## Layouts

A layout wraps every template in the same structure. It's a whole builder, with `yield_content` where the template goes:

```crystal
# src/views/layouts/application.jbuilder
Jbuilder.new do |json|
  json.code 200
  json.data do |json|
    yield_content
  end
end
```

Pass it as the third argument:

```crystal
Jbuilder.embed "src/views/posts/show.jbuilder", io, "src/views/layouts/application.jbuilder"
```

```json
{"code":200,"data":{"id":1,"title":"Hello"}}
```

## Partials

A partial is a template that others reuse. Say once where your templates are:

```crystal
Jbuilder.templates "src/views"
```

Its first line names the variables it needs:

```crystal
# locals: user, active
json.id user[:id]
json.name user[:name]
json.active active
```

Save it as `src/views/users/profile.jbuilder`, and call it from any template with those variables:

```crystal
json.author do |json|
  json.partial! "users/profile", user: post[:author], active: true
end
```

The path must be a literal string, and starts at the folder you registered. A partial sees only what you pass, and can't change the caller's variables. A wrong path, or a missing or extra variable, is a compile error.

`partial!` works in template files only, not in `Jbuilder.new` blocks.

## Describe the structure

For documentation tools, a template can describe its fields in an `openapi` block. It has no effect on the JSON.

```crystal
json.id post[:id]
json.title post[:title]
json.author do |json|
  json.partial! "users/profile", user: post[:author], active: true
end

openapi do
  field :id, Int64
  field :title, String, desc: "Title", eg: "Hello"
  field :author, Object, desc: "Author" do
    partial "users/profile"
  end
end
```

A template has at most one block, at its top level. It contains only `field :name, Type, option: value`, with an optional block for nested fields, and `partial "path"`. Option values must be literals.

`Jbuilder.openapi_templates("src/views")` returns all templates with their declarations, as `Jbuilder::OpenAPI::Template`. What the types and options mean is up to the tool. Runcobo makes [OpenAPI documents](https://runcobo.github.io/runcobo/guide/openapi) from them.

## Example

[kemal-jbuilder-example](https://github.com/shootingfly/kemal-jbuilder-example) uses it with Kemal.

## Contributing

Pull requests are welcome. Before you open one, run:

```sh
crystal spec
crystal tool format src spec
```

[CHANGELOG.md](CHANGELOG.md) lists what changed in each version.

## License

[MIT](LICENSE)
