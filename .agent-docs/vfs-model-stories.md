# VFS model user stories

The VFS model was built around text documents: a file carries `text` in memory, and `origin` records where it came from. That supports eval-time selection and rewriting, but it is not a filesystem model.

The stories below describe a contract that separates the two roles. Ingest is **opaque**: `from-src` records `origin` and opens nothing. `text` exists only when a file is **authored**, and `edit` is its sole producer. The presence of `text` therefore means "these bytes came from Nix and outrank `origin`", which lets materialization choose a branch without guessing. Reading is `sundry.vfs.file.read`, a function that returns a thunk and never stores it. Entry kind is not represented on the node or checked at ingest; regular-file checks belong to consumers of bytes (`read` and `load-nix`).

These stories state the target model from a consumer's point of view. They define scope, not implementation order.

| status | meaning |
|---|---|
| **works** | implemented and covered by tests |
| **partial** | works for the in-memory model; the gap is at a physical stage or for non-text files |
| **missing** | no representation exists today |
| **out of scope** | deliberately excluded because the store cannot carry it |

## Authoring and importing

### US-01 — Generate a file from text

**As** a library user, **I want** to add generated content at a chosen VFS path, **so that** it composes with imported files.

- `file.from-text text` produces the file node `{ text = "..."; }`.
- `tree.place ["A" "B.txt"] (file.from-text text)` produces `{ A."B.txt" = { text = "..."; }; }`.
- Placement requires a non-empty segment list and validates its segments; `tree.place [] node` throws.
- Building the node performs no filesystem access.

**Status: works** — [from-text](../src/vfs/file/from-text.nix), [place](../src/vfs/tree/place.nix), and [insert](../src/vfs/tree/insert.nix).

### US-02 — Import a physical tree

**As** a library user, **I want** every regular file below a directory to appear at its path relative to that directory.

- Relative paths are computed against the given root, not the store or the working directory.
- `origin` preserves the input type: a path argument produces a path, and a string produces a string.
- Assembly lists the directory but **opens no file**. An imported file is opaque and holds only `origin`.
- No content classification happens, so text, binaries, and every byte sequence short of NUL import through one code path. Entry kind is not classified at ingest; `file.from-src` does not touch the filesystem and `tree.from-src` places every non-directory entry, including symlinks and special files.

**Status: works** — [file.from-src](../src/vfs/file/from-src.nix) records `origin` unchanged, and [tree.from-src](../src/vfs/tree/from-src.nix) enumerates non-directory entries and keeps symlinks. Physical empty directories are not modelled (US-13). Consumers validate entry kind at the byte boundary (US-12, US-20).

### US-03 — Query structure without reading content

**As** a library user, **I want** assembly and structure-only traversals to avoid reading files, **so that** large trees stay cheap to filter and inspect.

- Building a tree from disk does not read file contents.
- `path-strs`, merges, and path- or tag-based filters do not read physical contents.
- Decoding happens only through an explicit `sundry.vfs.file.read` call, and the returned string is never stored in the tree.

**Status: works** for structure traversals: the read is lazy and never forced by `path-strs` or merge. Under the target contract it becomes unconditional instead of depending on the laziness of a thunk.

### US-04 — Keep provenance

**As** a library user, **I want** to know a file's physical location independently of its logical path.

- `origin` accepts a path, a string, or a derivation.
- Path rewrites leave `origin` unchanged.
- `get-relative-to` resolves a path under a known root to its node.
- Materialization replaces `origin` with the new store path.

**Status: works** — [data-model.md](data-model.md) defines the field.

## Rearranging and selecting

### US-05 — Rewrite logical paths

**As** a library user, **I want** to move files within the tree without touching their physical origin.

- The callback returns `{ path, value }`; `omit = true` drops the file.
- Each file maps to zero or one file: relocation is allowed, splitting is not.
- Collisions in the rebuilt tree throw.

**Status: works** — [reform](../src/vfs/tree/reform.nix).

### US-06 — Merge trees

**As** a library user, **I want** to combine trees assembled from different sources.

- Disjoint trees merge structurally, recursing through shared directories.
- A file/file or file/dir collision throws with the colliding path.
- A malformed branch unique to one input passes through: validation is collision-only.

**Status: works** — [merge](../src/vfs/tree/merge.nix) and the `dirs` resolver.

### US-07 — Annotate and select by tags

**As** a library user, **I want** tags in path segments to drive selection without polluting the logical path.

- `{key:value}` is stripped from the logical segment and recorded in the per-segment `tag-list`.
- `strip-tags` removes annotations and `tag-list`; it is idempotent.
- Tag queries drive select, filter, walk, and reform variants.
- Resolving an already-resolved tree throws.

**Status: works** — [tag-resolution.md](tag-resolution.md).

### US-08 — Evaluate Nix files lazily

**As** a library user, **I want** selected `.nix` files to become expressions without importing the whole tree.

- Matching files gain `expr`.
- `expr` is lazy; a missing or invalid origin surfaces only when the import is forced.
- Relative imports inside a loaded file resolve against that file's directory.

**Status: works** — [load-nix](../src/vfs/tree/load-nix.nix).

## Materializing

### US-09 — Materialize a tree

**As** a library user, **I want** a VFS tree to become a store tree that a builder can consume.

- The result is `{ drv, tree }`.
- Every file becomes a file at the same relative path, with parent directories created.
- An authored file (`text`) is written; an opaque file (`origin` only) is copied.
- `tree` files drop `text` and every payload field, keep `tag-list`, and point into `drv`, so the result is opaque and can be copied again while tag selection still works.

**Status: works** — [materialize](../src/vfs/tree/materialize.nix) writes authored files from `builtins.toFile` results, copies opaque ones per file, and creates the parent directories of files.

### US-10 — Materialize content that stays out of Nix memory

**As** a library user, **I want** an opaque file's bytes to be copied rather than loaded into the evaluator, **so that** binaries, large files, and already-built store files work.

- A file with `origin` and no `text` is copied byte-for-byte.
- Eval never calls `readFile` on that `origin`.
- `origin` must be a path or a derivation for materialization (`to-store-sanitize` rejects plain strings). An out-of-store path is frozen by `builtins.path`, and a store location or derivation is passed straight to the copy.
- The copy is **per file**, which works because no file depends on a sibling.
- `sundry.vfs.file.read` on such a file still decodes; `materialize` never does.

**Status: works** — opaque files are copied without being read, and an out-of-store `origin` is normalized through [`to-store-sanitize`](../src/path/to-store-sanitize.nix) first. The copy is per file, which is sufficient because every file is an independent entry.

### US-11 — Preserve the executable bit

**As** a library user, **I want** a script in the tree to arrive executable.

- Copying an opaque file preserves the source mode the store can express: `0555` for executable files, `0444` otherwise.
- Writing an authored file yields a non-executable file, because a Nix string carries no mode. A script that must stay executable travels as opaque.
- No other mode is promised, because the store canonicalizes files and directories.

**Status: works** — opaque files are copied from their source with the builtin `cp`, so an executable source arrives executable. Authored files are copied from a `toFile` store object and stay `0444`; that is the documented limitation of the authored branch.

### US-12 — Symlinks survive as origins until bytes are consumed

**As** a library user, **I want** a link in a source tree to stay an origin through structure-only stages, and to be rejected or resolved only when bytes are actually used.

- A VFS tree holds documents: bytes at a path. A link points to bytes elsewhere, and `builtins` exposes no `readlink`, so eval cannot learn where it points.
- `file.from-src` and `tree.from-src` therefore record the link path as `origin` without following it, just like any other entry. Structure-only transformations (`resolve-tags`, `filter`, `merge`, `reform`, …) pass it through unchanged.
- `read` and `load-nix` reject a symlink origin through `file.is.readable` / `file.is.importable`, because `readFileType` reports `symlink` rather than `regular`. This also avoids unbounded or host-state-dependent reads.
- `materialize` does not validate: the builtin `cp` dereferences a file link into its target's bytes and rejects a directory link. A relative link can point above the root, and an absolute one names mutable host state; those consequences belong to the caller that chose to materialize the tree.
- Preserving a link in the output is not an option: the store object carries bytes, and a pointer would keep it dependent on a context that may disappear.

**Status: works** — [file.from-src](../src/vfs/file/from-src.nix) and [tree.from-src](../src/vfs/tree/from-src.nix) keep links as `origin` with no check; [read](../src/vfs/file/read.nix) and [load-nix](../src/vfs/tree/load-nix.nix) reject them through `is.readable` / `is.importable`; [materialize](../src/vfs/tree/materialize.nix) dereferences file links with `cp` (see [materialize.md](materialize.md#links-that-remain-possible)).

### US-13 — Empty directories are not part of the model

**As** a maintainer, **I want** the treatment of empty directories to be explicit, **so that** nobody chases a non-goal.

- `{}` is a valid directory node, and structure-only operations preserve it.
- A physical empty directory does not become a node: import discovers files, and a directory with no files has nothing to import.
- Materialization creates only the parents of files, so an empty branch with no files is not recreated.
- This is deliberate. A VFS tree is a tree of documents; an empty directory carries no document and no bytes.

**Status: out of scope** — import and materialization are file-oriented by contract.

### US-14 — Treat names as data

**As** a library user, **I want** arbitrary file names to round-trip.

- Names containing spaces, `$`, backticks, quotes, newlines, backslashes, and leading `-` arrive unchanged.
- No name undergoes shell expansion.

**Status: works** — paths travel to the builder as JSON and are joined with `path join`, so `$`, backticks, quotes, newlines, backslashes, spaces, and leading `-` arrive unchanged and are never expanded. A test covers a leading `-` and a literal `$` in a file name.

### US-15 — Handle arbitrary bytes

**As** a library user, **I want** binary content to work, or to fail early with a clear message.

- Opaque content is copied byte-for-byte, so NUL and every other byte sequence round-trip.
- Only an explicit `file.read` on such a file can fail, at that call and not at assembly.

**Status: partial** — non-NUL bytes survive a write; NUL aborts only because the current path reads every file. Opaque copying removes the limitation entirely.

### US-16 — Materialize a subset

**As** a library user, **I want** to materialize only the files I selected.

- Selection uses path or tag predicates.
- Authored files in the selection are written; unselected authored files are not.
- Opaque files in the selection are copied, and only selected files are copied: dereferencing means a file does not drag its siblings along.
- A selection over an ingested tree contains only regular files, so no selected file depends on an unselected sibling.

**Status: partial** — selecting by path or tag and then materializing works for authored files; one opaque file in the selection aborts.

### US-17 — Depend only on the tree

**As** a library user, **I want** output that does not depend on the surrounding environment.

- The result is independent of working directory, `umask`, locale, uid, mtime, and builder environment variables.

**Status: works** for the shell surface — names and content are escaped, so builder environment variables do not leak into paths or bytes. Mode and timestamps still normalize by store rules, which is the documented contract.

### US-18 — Keep content out of the derivation

**As** a library user, **I want** the tree's store object to reference content rather than embed it, **so that** derivation size does not grow with total content size.

- Authored content travels through `builtins.toFile`, so the derivation expression carries store paths.
- Opaque content is copied from its origin, so its bytes never enter the expression.
- Per-file rebuild is **not** a goal: the tree is one store object, so a consumer of the tree rebuilds when any byte changes. Splitting it into a derivation per file costs ≈20 ms per file against ≈30 µs for copying, and buys only avoided re-copies.

**Status: works** — authored content is content-addressed by `builtins.toFile`, so the derivation carries store paths; opaque content is copied from its origin. One derivation per tree, as [materialize.md](materialize.md#why-not-one-derivation-per-file) argues.

## Contracts and safety

### US-19 — One file type, two payload states

**As** a library author, **I want** traversals, merges, tag resolution, and path rewrites to accept opaque and authored files alike.

- Both states are files: `vfs.node.is.file` accepts `{ origin }` and `{ text }`.
- The state is presence-based: `text` present means authored and outranks `origin`; absent means opaque. `sundry.vfs.file.is.opaque` exposes that test.
- No heuristic distinguishes them, so `materialize` branches on `node ? text` and nothing else.
- Structure-only operations never read, and `sundry.vfs.file.read` never stores what it reads.

**Status: works** — [opaque](../src/vfs/file/is/opaque.nix) tests presence, ingest produces opaque files, and `materialize` branches on it.

### US-20 — Reject non-regular origins at byte-consuming boundaries

**As** a library user, **I want** an origin that cannot be read or imported to fail before opening it, **so that** a fifo or directory does not block or abort unrelated evaluation.

- `builtins.readFileType` reports four kinds: `regular`, `directory`, `symlink`, and `unknown`. `unknown` is the catch-all for fifo, socket, and device, which the evaluator cannot tell apart and does not need to.
- Ingest does not classify: [file.from-src](../src/vfs/file/from-src.nix) records `origin` and [tree.from-src](../src/vfs/tree/from-src.nix) keeps every non-directory entry, so symlinks and special files survive structure-only stages as origins.
- `sundry.vfs.file.is.readable` gates `read` and `sundry.vfs.file.is.importable` gates `load-nix`; both require `readFileType origin == "regular"` (importable also requires an opaque file with an `origin`). The checks throw a descriptive error naming the VFS path or file kind.
- `file.read` and `load-nix` run these checks lazily when the bytes are demanded, so assembling or traversing a tree does not query the filesystem.
- `materialize` does not validate; copying is its consumer boundary and `cp` handles file links, rejects directory links, and may block on a fifo.

**Status: works** — [read](../src/vfs/file/read.nix) and [load-nix](../src/vfs/tree/load-nix.nix) reject non-regular origins via `is.readable` / `is.importable`.

### US-21 — Exclude unrepresentable metadata explicitly

**As** a maintainer, **I want** the model's exclusions written down.

- Ownership, ACLs, xattrs, mtime, hardlink identity, and sparse layout are not represented.
- The documented normalization is the contract.

**Status: out of scope** — the store cannot carry them.

### US-22 — Keep relative imports working while loading

**As** a library user, **I want** a loaded `.nix` file to import its siblings.

- `origin` is not normalized to a per-file store copy.
- Whole-tree copies keep siblings together.
- `load-nix` imports the exact `origin` value.

**Status: works** — [load-nix](../src/vfs/tree/load-nix.nix).

### US-23 — Compose and build a project

**As** a library user, **I want** several sources plus generated files to become one buildable tree.

- Imported trees and generated files merge into one VFS.
- Tags select the files to interpret.
- Materialization yields the build input; the Python wrapper consumes it as an application.
- A tree mixing authored files (the generated `pyproject.toml`) with opaque files (the imported source) materializes by writing one and copying the other.
- The source root is the wheel root.

**Status: works** — subject to the layout contract in [python-script.md](python-script.md).

### US-24 — Never classify content

**As** a library author, **I want** ingest to avoid deciding whether a file is text, **because** eval cannot detect it and does not need to.

- Ingest records `origin` and nothing else. It has no predicate parameter and never probes bytes.
- A consumer that wants text calls `sundry.vfs.file.read` and accepts the decode risk at that point; `edit` promotes the result to authored content.
- No eval code branches on a failed `readFile`.

Why it cannot be detection:

- `readFileType` returns `regular` for an ELF binary and for a Markdown file alike; entry kind says nothing about content.
- The only in-eval signal is the absence of NUL, and the failure is not catchable: `tryEval (stringLength (readFile elfPath))` re-throws `the contents of the file '…' cannot be represented as a Nix string`. `builtins` exposes no size, `stat`, or prefix read, so magic bytes are unreachable; `readFile` decodes the whole file before returning.
- `hashFile` does read raw bytes of a binary, but yields only a digest.
- A build-time probe works: a `runCommand` compares `wc -c` with `tr -d '\0'`, read back via `readFile`, and returns `text` for an ELF-free script and `binary` for ELF. However, it is IFD: a build per file during evaluation, forbidden under `--pure-eval`, and invalidated by any content change.
- Non-UTF-8 bytes are not a signal: Nix strings are byte strings and `\xff\xfe\x01` passes. The boundary is exactly the byte `0x00`.

**Status: works** — ingest records `origin` without reading or classifying, and `sundry.vfs.file.read` makes decoding a local, explicit choice.

### US-25 — Read without authoring

**As** a library user, **I want** to read a file's contents without turning it into an edit.

```nix
sundry.vfs.file.read :: file -> text
```

- Returns `file.text` when authored, otherwise a lazy `builtins.readFile file.origin`.
- The returned thunk is never stored in the tree, so reading leaves the payload state unchanged.
- A consumer that only inspects contents (filtering, templating, logging) can read a whole tree without promoting any file to authored.
- The costs of decoding, chiefly a NUL abort, belong to the caller that asked.
- It takes a file, not a path, so it cannot name a VFS path in an error; callers reach it through `is.file` or `halt`.

**Status: works** — [read.nix](../src/vfs/file/read.nix) rejects non-files and non-readable origins, then returns authored text or a lazy `readFile` thunk.

### US-26 — `edit` is the only content author

**As** a library author, **I want** one file-level operation that changes contents, **so that** an authored payload can never coexist with a location that silently wins.

```nix
sundry.vfs.file.edit :: (text -> text) -> file -> file
```

- Sets `text = fn (read file)` and drops `origin` and `expr` through `file.overwrite`.
- A rewrite is local: `edit` takes a file, not a tree; a tree-level transformation applies it per file.
- Any operation that changes contents routes through `edit`. No code writes `text` in place while leaving an `origin` that describes the old bytes.
- Removing `text` reverts the file to opaque, so dropping an edit is an explicit choice.
- Arguments are function first, file last, matching the data-last convention of the other `vfs.file` helpers.

**Status: works** — [edit.nix](../src/vfs/file/edit.nix) is the only writer of `text` in library code, and no traversal writes it: `walk`, `reform`, `filter`, `collapse`, and `select` only pass files to a caller-supplied callback. Text rewrites inside the `walk` and `reform` test blocks are test callbacks, not library behavior.

## Model axes

| axis | target | where it stands |
|---|---|---|
| payload state | opaque at ingest; authored only through `edit` | works (US-02, US-19, US-25, US-26) |
| file content | `text` present means authored and outranks `origin` | works (US-10, US-19) |
| entry kind | unrepresented on the node; any non-directory entry survives as `origin` and regular-file checks happen at `read`/`load-nix` | works (US-12, US-20) |
| mode | preserved for opaque files; `0444` for authored | works (US-11) |
| directories | structural `{}`; empty physical directories are not modelled | out of scope (US-13) |
| names | byte-faithful and shell-safe | works (US-14, US-17) |
| provenance | a location in both states, never the payload of an authored file | works (US-04, US-19) |
| laziness | nothing read at ingest; `read` returns unretained thunks | works (US-03, US-25) |
| store object | one derivation carrying store paths, not bytes | works (US-18) |

## What the stories force

- `text` is a declaration, not a cache. Presence means "these bytes came from Nix"; absence means "copy the location". One bit of state, no heuristic.
- Reading and authoring are different operations. `sundry.vfs.file.read` returns a thunk and never stores it; `sundry.vfs.file.edit` is the only writer of `text`. A transformation that rewrites contents without `edit` is a silent bug.
- Ingest is opaque, so eval never opens a file. The decode risk, a NUL abort, moves to the caller that explicitly asks; non-regular origins are rejected at `read`/`load-nix` with their VFS path or file description.
- Links are not content, and eval cannot see a target (`readlink` is absent), so a link stays an opaque `origin` through structure-only stages. Reading or importing it is rejected; materialization dereferences a file link's target bytes.
- Copying is per file because every ingested entry is independent; nothing in the tree depends on a sibling.
- Most of the physical step is a plain copy: `cp` preserves modes, and `builtins.toFile` keeps authored content out of the derivation expression. The library's own work is path mapping and the payload branch, not reimplementing a copy.
