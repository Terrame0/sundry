# Tag resolution

[`sundry.vfs.tree.resolve-tags`](../src/vfs/tree/resolve-tags.nix) reads the annotations embedded in every original VFS path segment. It turns them into a cleaned logical path and attaches a `tag-list` to each file.

## Segment syntax

Each top-level `{...}` block declares one tag. A supported block contains at most one `:`. The text before it is the key, and the comma-separated text after it is the set of values.

| original segment | cleaned segment | tag-set entry |
|---|---|---|
| `A` | `A` | `{}` |
| `A{a}` | `A` | `{ a = ""; }` |
| `A{a:}` | `A` | `{ a = ""; }` |
| `A{a:1}` | `A` | `{ a = "1"; }` |
| `A{a:1,2}` | `A` | `{ a = ["1" "2"]; }` |
| `A{a:1}{b:2}` | `A` | `{ a = "1"; b = "2"; }` |

Multiple blocks in one segment are merged with `sundry.attrs.merge.no-collision`, so repeating a key within that segment throws. There is no escaping layer and no grammar validation: use `{`, `}`, `:`, and `,` only as documented delimiters. An unsupported block with extra colons is not guaranteed to throw, because the current parser can discard intermediate components.

The `=` segments used by [test fixtures](test-naming.md) are ordinary directory names, not part of this syntax.

## Path and `tag-list`

Every original segment contributes exactly one tag-set, and a segment with no annotations contributes `{}`. Entries stay in root-to-file order and include the file filename:

```nix
["={a:1}" "A" "B{b:2,3}"]
# cleaned path: ["=" "A" "B"]
# tag-list:    [{a = "1";} {} {b = ["2" "3"];}]
```

All annotation blocks are removed from each logical path segment. Existing file fields remain, so `origin` continues to name the original physical path with its annotations.

`resolve-tags` owns `tag-list`. A file that already carries the field marks an already-resolved tree. Instead of silently overwriting it, `resolve-tags` throws per such file when the rebuilt fields are demanded. Call it once per assembly, before any tag query; see [gotchas.md](gotchas.md#resolve-tags-throws-on-an-already-resolved-tree).

To hand a tree to a pipeline that owns its own tag logic, neutralize it first with [`sundry.vfs.tree.strip-tags`](../src/vfs/tree/strip-tags.nix). That function removes annotation blocks from logical segments and drops any existing `tag-list`. It is idempotent on both dirty and resolved trees. `origin` is left untouched, because it names provenance rather than tags.

`resolve-tags` rebuilds the cleaned tree through generic `attrs.reform`. As a result, cleaned-path overlaps use structural `recursive.no-collision` rather than the VFS-aware `dirs` resolver. Collision errors surface only when the relevant rebuilt fields are demanded. The exact overlap hazard and avoidance rule are described in [gotchas.md](gotchas.md#reform-collision-handling-is-structural-not-vfs-aware).

Tag-aware functions consume `tag-list` according to [tag-matching.md](tag-matching.md); they do not synthesize missing tags.
