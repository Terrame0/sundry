# VFS lifecycle

VFS operations transform trees of the node shapes defined in [data-model.md](data-model.md). They keep the logical VFS path separate from a file's physical `origin`.

## Constructors and placement

[`file.from-text`](../src/vfs/file/from-text.nix) and [`file.from-src`](../src/vfs/file/from-src.nix) return a bare file node. They do not know the path where the file will live:

```nix
sundry.vfs.file.from-text "contents"
# => { text = "contents"; }
```

Placement is a separate tree operation. [`tree.place`](../src/vfs/tree/place.nix) wraps a node at a non-empty path and validates the path segments; [`tree.insert`](../src/vfs/tree/insert.nix) places a node and merges it into an existing tree:

```nix
sundry.vfs.tree.place ["A" "B.txt"] (sundry.vfs.file.from-text "contents")
# => { A."B.txt" = { text = "contents"; }; }

sundry.vfs.tree.insert ["A" "C.txt"] file existing-tree
```

`from-text` authors contents by adding `text` and no `origin`. `from-src` ingests a location: it records `origin` and **opens nothing**, without touching the filesystem. An imported file is therefore opaque, and its bytes stay on disk until something asks for them. `from-src` stores its `fs-path` argument unchanged, so a raw Nix path produces a path-typed `origin` and a string produces a string-typed one. [`node.is.file`](../src/vfs/node/is/file.nix) accepts a path, string, or derivation, and the derivation form matters downstream when a stage re-points `origin` at a build output.

Neither constructor type-checks `text`. [`node.is.file`](../src/vfs/node/is/file.nix) is the classifier that rejects a scalar non-string `text`; an attrset-shaped value is read as a directory, per [data-model.md](data-model.md). [`tree.from-src`](../src/vfs/tree/from-src.nix) enumerates the non-directory entries below a directory, places each with `tree.place` at its relative VFS path, and combines the results with `recursive.no-collision`. It does not check entry kinds: regular files, symlinks, and special files all become opaque file nodes, so a symlink survives structure-only stages as an `origin` pointing at the link.

Ingest is opaque by contract. `file.from-src` does no filesystem call at all; `tree.from-src` only enumerates names and records `origin`, and calls no reader. A decoded file exists only when the consumer asks for one through `sundry.vfs.file.read`. That rejects a non-file or non-readable file, then returns `file.text` when the file is authored and otherwise a lazy `builtins.readFile file.origin`. The thunk is returned and never stored, so reading leaves the node opaque. The caller who asked pays the decoding cost, chiefly a NUL abort, rather than everyone who assembled the tree.

Entry kind is not represented in the node and is not checked at ingest. `readFileType` reports `regular`, `directory`, `symlink`, or `unknown`; the last covers fifo, socket, and device. The checks live where `origin` is consumed as bytes: [`file.is.readable`](../src/vfs/file/is/readable.nix) requires an authored file or a regular origin for `read`, and [`file.is.importable`](../src/vfs/file/is/importable.nix) requires an opaque file with a regular origin for `load-nix`. Both reject `symlink`, `directory`, and `unknown` origins with a `throw` naming the VFS path or file. `materialize` does not validate: its `cp` dereferences a symlink to a regular file, rejects a directory link, and can hang on a fifo; the dangling-link exit-code gotcha applies too. See [materialize.md](materialize.md#non-regular-entries-are-not-rejected-at-ingest).

Opaque materialization copies one file at a time and needs no enclosing tree, because every ingested file is an independent entry. An out-of-store `origin` is normalized through [`to-store-sanitize`](../src/path/to-store-sanitize.nix), which calls `builtins.path` on the single path. A store-resident `origin` becomes a string that keeps its store object alive. The builder copies it with the builtin `cp`, which dereferences a file link and rejects a directory link. Per-file store copies break relative `.nix` imports only because `import` reads `origin` directly, not through this step (see [gotchas.md](gotchas.md#per-file-store-copies-break-relative-imports)). [materialize.md](materialize.md) describes the copy.

## Assemble first, interpret later

Construction and semantic interpretation are separate stages. `from-src` is one way to populate a VFS, not the owner of the later lifecycle. A caller can assemble one tree from several physical directories, individual files, and files generated in Nix expressions. Generated files can hold design-system partials or other artifacts that do not exist in any source directory.

For example, the VFS-aware merge resolver described in [attrs-merge.md](attrs-merge.md) can combine several imported trees with a generated file:

```nix
sundry.attrs.merge.dirs.no-collision [
  (sundry.vfs.tree.from-src source-a)
  (sundry.vfs.tree.from-src source-b)
  (sundry.vfs.tree.place
    ["components{kind:partial}" "_tokens.scss"]
    (sundry.vfs.file.from-text generated-tokens))
]
```

Run `resolve-tags` after assembly so every source follows the same logical-path and tag rules. Keep `load-nix` as a separate stage because importability is a property of an individual file. Physical files can have `origin`, while generated text files do not have one unless they are materialized first. The caller can select the intended Nix files, materialize generated Nix files when necessary, and load only that subset without forcing unrelated generated files through `from-src` or `load-nix`.

## Transformation stages

| operation | input requirement | file fields after the operation |
|---|---|---|
| `file.from-text` | string contents | `text` (authored, no `origin`) |
| `file.from-src` | any path-like location | `origin` only; nothing is read or checked |
| `tree.place` | non-empty VFS path, file or directory node | returns a tree with the node at the path |
| `tree.insert` | VFS path, node, target tree | returns the merged tree; collisions throw |
| `tree.from-src` | path to a directory | `origin` only per non-directory entry; nothing is read, entry kinds preserved |
| `sundry.vfs.file.read` | readable file (`text` or regular `origin`) | unchanged; returns `text` or a lazy `readFile origin` thunk |
| `sundry.vfs.file.edit fn` | file with `text` or `origin` | `text = fn (read file)`; `origin` and `expr` dropped |
| [`tree.resolve-tags`](../src/vfs/tree/resolve-tags.nix) | valid VFS tree without `tag-list` | existing fields plus `tag-list`; logical paths are cleaned |
| [`tree.strip-tags`](../src/vfs/tree/strip-tags.nix) | valid VFS tree | `tag-list` removed; logical paths are cleaned |
| [`tree.load-nix`](../src/vfs/tree/load-nix.nix) | importable file (`opaque` with regular `origin`) when the import is demanded | existing fields plus `expr` |
| `tree.load-nix-with fn` | importable file when `fn` demands the imported value | existing fields plus `expr = fn path file imported` |
| [`tree.materialize name`](../src/vfs/tree/materialize.nix) | every file has `text` or `origin` | returns `{ drv, tree }`; every file's `text` and other payload fields are removed, `origin` points into `drv`, and `tag-list` is kept |

`resolve-tags` is explained in [tag-resolution.md](tag-resolution.md). Tag-aware selection and `*-within-tag` transformations require its `tag-list` field, and they do not synthesize missing tags. `strip-tags` removes annotations and `tag-list` for handing a tree to a pipeline that owns its own tag logic. Unlike `resolve-tags`, it is idempotent and safe on an already-resolved tree.

`load-nix` and `load-nix-with` visit every file regardless of extension. Nix keeps `import file.origin` lazy, so `file.is.importable` and the import itself run only when the callback or its stored `expr` demands the import; an unimportable file (authored without `origin`, symlink, directory, fifo) throws a descriptive `throw` at that point. Select the intended files before loading if the tree also contains non-Nix files.

`materialize` returns two related values:

```text
{
  drv = store object containing all materialized files and their parent directories;
  tree = VFS index whose file origins point inside drv and whose tag-lists are kept;
}
```

Each file is materialized according to its payload state:

| state | action |
|---|---|
| authored (`text` present) | write `text`; `origin` is provenance only and is not read |
| opaque (`origin` only) | copy `origin` byte-for-byte, preserving the executable bit |

The branch is presence-based, so there is no guess between "text or origin". An authored file always wins over its own `origin`, which makes `edit` reliable: changing contents never leaves a stale location that silently takes priority.

Materialization always builds. Eval turns the tree into a JSON plan of store paths, and a nushell builder replays it with `cp` and `mkdir`. There is no evaluation-time shortcut: a tree that needs no rewrite and has no authored file needs no materialization at all, and the caller passes the path. [materialize.md](materialize.md) gives the tool matrix, measured costs, and why a derivation per file is not worth it.

The builtin `cp` dereferences a file link and rejects a directory link with an error. A working-copy dangling link fails in `to-store-sanitize`. A store-resident dangling or cyclic link is dropped with exit code `0` (see [gotchas.md](gotchas.md#nushells-builtin-cp-exits-0-when-a-link-dangles)). Since ingest preserves symlinks, these cases can be reached from an ingested tree, not only from hand-built files; a fifo in the tree can also block `cp`.

Returning this attrset checks nothing about contents. Demanding the store object walks the tree's paths and includes `text` for authored files. Opaque files contribute their location, not their bytes, so a large binary does not enter the derivation expression. Translation is still per tree: one change anywhere rebuilds the whole output.

Continue VFS transformations through `result.tree`, and use `result.drv` when a build input needs the physical file tree. Materialization deliberately drops `text` so memory contents cannot drift from the materialized file. The resulting tree is opaque, and a second materialization copies rather than rewrites. `tag-list` is preserved because it describes the logical path, which materialization does not change. Without it, tag selection on a materialized tree would be impossible, since the tags are not recoverable from the stripped segments.

The implementation copies each opaque file individually after normalizing its `origin` through `to-store-sanitize`, which is the target strategy. [materialize.md](materialize.md) explains why tree-scoped and per-file strategies lose. [vfs-model-stories.md](vfs-model-stories.md) tracks what remains open.

## Traversal boundary

`sundry.vfs.tree.{walk, collapse, reform, filter, path-strs}` use `sundry.vfs.node.halt` as the generic traversal `halt`. They recurse through directories, expose complete files to callbacks, and report demanded malformed children with their path. The root attrset remains the directory container and is not passed to `halt`.

See [attrs-traversal.md](attrs-traversal.md) for callback variants and the differing strictness of `walk`, `collapse`, `reform`, and `filter`. Physical empty-directory behavior and structure-only validation are covered in [gotchas.md](gotchas.md).
