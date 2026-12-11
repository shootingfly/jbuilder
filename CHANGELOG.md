# Changelog

## 1.2.0 - 2026-12-11

- Read a top-level `openapi do ... end` block in templates as a structure declaration and remove it from the rendering code; nested or repeated blocks are compile errors.
- Add `Jbuilder.openapi_templates(root)`, which exports every template with its declaration, written field names and rendered partials.
- Compile templates embedded without a registered root through the same template compiler, so they support `openapi` blocks too.

## 1.1.0 - 2026-11-21

- Add compiled partial templates with explicit locals and isolated scopes.
- Reject missing, unknown, duplicate and runtime partial arguments at compile time.
- Render parsed values and nested arrays, tuples, hashes and named tuples natively.
- Preserve existing builder, layout and embedded-template behavior.

## 1.0.0

- Support Crystal 1.0.0.
