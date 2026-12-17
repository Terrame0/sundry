# Module layout

How files under `src/` are organized and how that organization maps to the public `sundry.*` namespace.

## File path = namespace path

The assembler ([assembly.nix](../assembly.nix)) walks every `.nix` file under `src/`. It exposes the file's attributes, except `tests`, at `sundry.<dirname>`, where `<dirname>` is the file's directory relative to `src/`. The filename itself is dropped.

| File | Exports at | Function ends up at |
|---|---|---|
| [src/vfs/tree/reform.nix](../src/vfs/tree/reform.nix) | `sundry.vfs.tree` | `sundry.vfs.tree.reform` |
| [src/vfs/tree/filter.nix](../src/vfs/tree/filter.nix) | `sundry.vfs.tree` | `sundry.vfs.tree.filter`, `sundry.vfs.tree.filter-within-tag` |
| [src/vfs/tree/load-nix.nix](../src/vfs/tree/load-nix.nix) | `sundry.vfs.tree` | `sundry.vfs.tree.load-nix`, `sundry.vfs.tree.load-nix-with` |
| [src/vfs/tree/select.nix](../src/vfs/tree/select.nix) | `sundry.vfs.tree` | `sundry.vfs.tree.select-by-tag` |
| [src/vfs/file/get-tag-pos.nix](../src/vfs/file/get-tag-pos.nix) | `sundry.vfs.file` | `sundry.vfs.file.get-tag-pos` |
| [src/boolean/operands/tag.nix](../src/boolean/operands/tag.nix) | `sundry.boolean.operands` | `sundry.boolean.operands.tag`, `sundry.boolean.operands.deepest-tag` |
| [src/vfs/tag/faceted-match.nix](../src/vfs/tag/faceted-match.nix) | `sundry.vfs.tag` | `sundry.vfs.tag.faceted-match` |
| [src/list/permutations.nix](../src/list/permutations.nix) | `sundry.list` | `sundry.list.permutations` |

Choose the filename to match the contents: a single function gets the function's name, and a cohesive cluster gets a name describing the cluster.

Each module receives the shared library arguments (`sundry`, `lib`, `pkgs`, `flake-dir`, and `fixtures-dir` as needed) and returns an attrset of exports. `flake-dir` is a path (`./.` from the flake), and `fixtures-dir` is `flake-dir + "/test-fixtures"`. Build a location with `flake-dir + "/path"` or `fixtures-dir + "/path"`, never with `"${flake-dir}/path"`, because interpolating a path copies the tree to the store (see [gotchas.md](gotchas.md#store-path-context-survives-string-operations)). The assembly is a lazy fixed point, so modules may call other `sundry.*` functions regardless of filesystem discovery order. `tests` is the one reserved top-level attribute, and the framework removes it from public exports. Two modules may contribute different attributes to one namespace, but the assembly throws if they export the same terminal attribute path.

## When to split, when to keep together

The criterion is cohesion, not file count. Keep things together when they are uniform: same input shape, same return shape, same test fixture, same conceptual domain. Reading the file should require holding **one** mental model. Split when it requires two.

Examples of cohesive clusters that live in one file:

- [src/vfs/path/getters.nix](../src/vfs/path/getters.nix): `get.{name, stem, ext, str}`, facets of one object.
- [src/vfs/path/setters.nix](../src/vfs/path/setters.nix): `set.{name, stem, ext}`, the mirror of `get`. It reuses the getters to round-trip a path's name.
- [src/list/accessors.nix](../src/list/accessors.nix): `at`, `incl-init`/`incl-tail`, `excl-last`/`excl-head`. These are list-edge accessors with the same shape.
- [src/str/find-after.nix](../src/str/find-after.nix): `find-after` and `rfind-after`, mirror functions.
- [src/str/trim.nix](../src/str/trim.nix): `trim`, `trim-left`, `trim-right`, same shape.
- [src/attrs/compare.nix](../src/attrs/compare.nix): `compare`, `compare-until`, and `compare-shallow` (the latter two generalize the halt condition).

Related operations still belong in separate files when their callback and result contracts differ. The VFS traversal specializations are split into [reform.nix](../src/vfs/tree/reform.nix), [filter.nix](../src/vfs/tree/filter.nix), [collapse.nix](../src/vfs/tree/collapse.nix), and [walk.nix](../src/vfs/tree/walk.nix). Each file owns one operation family and its tests.

The split usually pays off when the test block, rather than the function block, makes the file hard to read.

## Where helpers live

A helper goes in the namespace whose domain it operates on, not in the namespace that happens to call it. [src/vfs/file/get-tag-pos.nix](../src/vfs/file/get-tag-pos.nix) walks a file's `tag-list`, so it lives in `vfs/file/` next to the node fields it reads, not wherever it is called from. [src/vfs/tag/faceted-match.nix](../src/vfs/tag/faceted-match.nix) is consumed only by the [`tag` and `deepest-tag`](../src/boolean/operands/tag.nix) boolean operands, yet it lives in `vfs/tag/`, not `boolean/`. It is *about* a tag-set matched against a tag-spec and knows nothing about boolean expressions. Co-locating with the data type beats co-locating with the consumer.

The domain is the side of the signature the function is *about*, not a mechanical pick of the argument or return type. [src/vfs/path/from-str.nix](../src/vfs/path/from-str.nix) (`string → path`) and `get.str` (`path → string`) both live in `vfs/path/`, even though one takes and the other returns a plain string. `path` is what each is about, and `string` is just raw material. By contrast, [src/str/to-segments.nix](../src/str/to-segments.nix) (empty-aware split, `sep → string → [string]`) knows nothing about paths, so it lives in `str/`. `from-str` reuses it and adds the path-specific `/` and trim. Ask "what type is this *about*?", not "what type is in the signature?".

## Renaming / restructuring

A split or move usually shifts the public namespace. Check call sites with `rg` first. Internal-only callers update in the same commit, while external consumers need a deprecation path.
