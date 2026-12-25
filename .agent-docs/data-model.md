# VFS data model

Everything under `sundry.vfs` works with two shapes: the **node tree** and the **path**.

## Node

A valid node is an attrset that is either a **file** or a **directory** (a subtree). The predicates under [`sundry.vfs.node`](../src/vfs/node/) classify nodes:

| predicate | returns |
|---|---|
| `sundry.vfs.node.is.file node` | `true` when the node has a string `text` or a path-, string-, or derivation-typed `origin` |
| `sundry.vfs.node.is.dir node` | `true` when the node is not a file and every value is an attrset, so `{}` is a directory |
| `sundry.vfs.node.validate path node` | `true` for a well-formed node; **throws** for a non-attrset or a node that is neither a file nor a directory |
| `sundry.vfs.node.halt path node` | the traversal `halt`: classifies the node once and returns `true` for a file and `false` for a directory, **throwing** otherwise |

Predicates under [`sundry.vfs.file.is`](../src/vfs/file/is/) inspect files:

| predicate | returns |
|---|---|
| `sundry.vfs.file.is.opaque file` | `true` when the node is a file without `text`, meaning its bytes exist only at `origin` |
| `sundry.vfs.file.is.readable file` | `true` when the file is authored, or its `origin` is a regular file |
| `sundry.vfs.file.is.importable file` | `true` when the file is opaque and its `origin` is a regular file |

File fields:

| field | type | meaning |
|---|---|---|
| `text` | string | authored contents; **authoritative over `origin`** |
| `origin` | path \| string \| derivation | the file's physical location, and the bytes to copy when `text` is absent |
| `tag-list` | list of attrsets | root-to-file tags, exactly one attrset per original path segment; written by `resolve-tags`, removed by `strip-tags` |
| `expr` | any Nix value | lazy imported or derived payload attached by `load-nix` / `load-nix-with` |

A file is always in one of two payload states:

| state | fields | meaning | materialization |
|---|---|---|---|
| **opaque** | `origin` | bytes exist only at `origin`, and eval never read them | copy `origin` as-is |
| **authored** | `text`, optionally `origin` | `edit` or `from-text` supplied the contents | write `text` |

Because the states are distinguished by presence, `text` is not a cache. It is a declaration that the bytes came from Nix and take precedence over `origin`. Only authoring operations attach `text`, and no read path stores it. This makes the two states unambiguous: there is no "lazy text that might be a view or an edit", so `materialize` needs no heuristic. If `text` is present, the file is authored; if it is absent, materialization copies `origin`.

In both states, `origin` records provenance. `edit` drops it when authoring, because the new bytes no longer come from the old location; a hand-built authored file may still carry one.

Reading is a function, not a field:

```nix
sundry.vfs.file.read :: file -> text
```

It rejects a non-file or a non-readable file with an explicit `throw` (using `node.is.file` and `file.is.readable`). For a readable file it returns `file.text` when authored and otherwise a lazy `builtins.readFile file.origin`. The thunk is returned and never stored, so reading does not change the node's state. Reading an opaque file is still a deliberate choice by the consumer and can abort on NUL; a symlink is rejected as not readable instead of being dereferenced, and a fifo origin is not regular so it is rejected before `readFile` can block (see [gotchas.md](gotchas.md#readfile-follows-symlinks-and-its-failures-are-uncatchable)).

Authoring is file-level:

```nix
sundry.vfs.file.edit :: (text -> text) -> file -> file
```

It sets `text = fn (read file)` through `file.overwrite`, which drops the old `origin` and `expr` along with the previous payload. Every operation that changes contents goes through `edit`. No transformation rewrites `text` in place while leaving an `origin` that still describes the old bytes.

[`file.overwrite`](../src/vfs/file/overwrite.nix) replaces the payload fields (`text`, `origin`, `expr`) of `lhs` with `rhs` and keeps the remaining metadata, such as `tag-list` and free-form fields. Fields present in `rhs` win over the preserved fields.

Both take a file rather than a path and are applied per file by a tree-level traversal. Neither can name a VFS path in an error, so callers reach them through `is.file` or `halt`. On a non-file, `read` throws an explicit "not a file" error; `edit` inherits that through `read`. `read` takes the file last and `edit` takes the function first, matching the data-last convention of the other `vfs.file` helpers.

Entry kind is not a field, and ingest does not constrain it. [`file.from-src`](../src/vfs/file/from-src.nix) only records `origin` without touching the filesystem, and [`tree.from-src`](../src/vfs/tree/from-src.nix) places every non-directory entry discovered by `listFilesRecursive`, including symlinks and special files. A symlink can therefore appear as an `origin` and survive structure-only transformations. The regular-file check happens where the bytes are consumed: `file.is.readable` gates `read`, `file.is.importable` gates `load-nix`, and `materialize` copies with `cp`, which dereferences a file link and rejects a directory link. Directory-ness remains structural.

File recognition takes precedence over every other field. Once `text` or `origin` has a valid file type, the whole attrset is terminal, and traversal does not inspect any child-shaped metadata inside it. This prevents a lazy `expr` payload from being forced. `expr` itself is not a discriminator: an attrset-valued expression must remain distinguishable from a directory containing a child segment named `expr`.

A directory maps a path segment to a child node:

```nix
{
  "A.txt" = { origin = "/…/A.txt"; };                      # opaque: copied
  "B.css" = { origin = "/…/B.css"; text = "…"; };          # authored: text wins
  "C.nix" = { origin = "/…/C.nix"; expr = v: v + 1; };     # opaque, lazy import
  sub = { "D.txt" = { text = "…"; }; };                    # generated, no origin
}
```

Without a valid file discriminator, every value must itself be an attrset for the node to be a directory. Consequently `{}` is a directory, `{ text = {}; }` is a directory containing an empty child directory under the segment `text`, and `{ unexpected = 1; }` is malformed. `sundry.vfs.node.validate` reports malformed nodes with their VFS path.

Field-producing transformations and their preconditions are documented in [vfs-lifecycle.md](vfs-lifecycle.md). The construction of `tag-list` is described in [tag-resolution.md](tag-resolution.md), and its query semantics live in [tag-matching.md](tag-matching.md).

Ingest implements the opaque half of this contract and leaves entry-kind validation to the consumers of bytes. [vfs-model-stories.md](vfs-model-stories.md) tracks what remains; empty directories are out of scope.

## Path

A path is a **list of segments**, not a string, and the last segment is the file name:

```nix
["A" "B" "C.txt"]
```

[from-str](../src/vfs/path/from-str.nix) converts `"A/B/C.txt"` to `["A" "B" "C.txt"]`, and `get.str` joins `["A" "B"]` into `"A/B"`.

Segments are validated rather than assumed safe. [`sundry.vfs.path.validate`](../src/vfs/path/validate.nix) rejects `""`, `.`, `..`, and any segment containing `/`, and it returns the path unchanged so it composes in a pipe. [from-str](../src/vfs/path/from-str.nix) runs validation, and [materialize](../src/vfs/tree/materialize.nix) runs it again for each file because attribute names become segments without passing through the parser.

Accessors mirror as getters ([getters.nix](../src/vfs/path/getters.nix)) and setters ([setters.nix](../src/vfs/path/setters.nix)). All of them take the path last so they compose in a pipe:

| getter | result on `["A" "C.txt"]` | setter | effect |
|---|---|---|---|
| `get.basename` | `"C.txt"` | `set.basename "x"` | replace the last segment |
| `get.stem` | `"C"` | `set.stem "x"` | replace the stem, keep the ext |
| `get.ext` | `"txt"` (or `""`) | `set.ext "x"` | replace the ext (`""` drops it) |

Stem and ext split on `.`, with the **last** component as the ext: `archive.tar.gz` gives stem `archive.tar` and ext `gz`.

The tree root is always a directory container, never a file at `[]`. File constructors return a bare file node without a path; [`tree.place`](../src/vfs/tree/place.nix) wraps a node into a tree at a non-empty path and validates its segments, while [`tree.insert`](../src/vfs/tree/insert.nix) merges a placed node into an existing tree with VFS collision checks. VFS directory traversals specialize the generic contract from [attrs-traversal.md](attrs-traversal.md) with `sundry.vfs.node.halt` as `halt`.
