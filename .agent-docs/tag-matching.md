# Tag matching

This document describes how a **tag-spec** queries a file's tags. The tag shape itself, `tag-list`, is a per-path-level list of tag attrsets; see [data-model.md](data-model.md) for its definition. The sections below cover the query semantics over that shape.

## A spec matches one tag-set: presence and value

[`sundry.vfs.tag.faceted-match`](../src/vfs/tag/faceted-match.nix) takes a `tag-set` (one `{ key = value; }` attrset) and a `tag-spec` and returns a bool. It is the per-set predicate from which every tag operand is built. Every key in the spec must be **present** in the tag-set. Its value entry then says which values count as a match:

| spec entry | the tag-set passes when |
|---|---|
| `key = "1"` or `key = ["1" "2"]` | `key` present **and** values intersect (`∩ ≠ ∅`) |
| `key = []` | `key` present, any value (wildcard) |

Keys combine with **AND** across the spec. Within one key, the value list combines with **OR**: a match requires hitting at least one value. Every key still requires presence, regardless of its value list. This is faceted-filter semantics: AND across facets, OR within a facet.

Value matching is set **intersection** ([list.intersect](../src/list/intersect.nix)), not subset. A file tag `hosts = ["desktop" "laptop"]` matches `hosts = "desktop"` because the sets overlap. Value terms are *additive*: adding more file values never removes a match. Negation, such as forbidding a value or requiring a key to be **absent**, is expressed at the expression level through [boolean.expr](../src/boolean/expr.nix), not inside the spec. For example, `!(tag { key = []; })` matches when `key` is absent.

An empty spec `{}` matches every tag-set. `key = []` is a presence wildcard, while `key = ""` asks for the concrete empty-string value produced by tag annotations such as `{key}`.

## Combining path levels

`tag-list` is a *list* of tag-sets (one per path level), while `faceted-match` decides a single set. `boolean.expr` binds operands to whatever value its caller supplies. File-wide consumers bind the complete `file.tag-list`, while `get-tag-pos` binds one singleton `[level]` at a time. The operand folds the supplied list into the set it tests, so `faceted-match` itself stays uniform.

**Membership — the [`tag`](../src/boolean/operands/tag.nix) operand** matches `faceted-match` against the **merged** set (`sundry.attrs.merge.concat tag-list`). Repeated keys are concatenated through `lib.toList`, and duplicate values are preserved. Callers like [select-by-tag](../src/vfs/tree/select.nix) bind the whole `tag-list` and let the operand merge:

```nix
select-by-tag (e: e.tag { b = "1"; }) dir      # file kept iff the merged set matches
```

Merging gives the desired quantifier behavior: a value match is **existential** over levels, meaning the value appears at *some* level. Negation over the merged set is therefore **universal**, so `!(tag { b = []; })` holds when `b` is on *no* level. Matching each level separately with `lib.any` would instead let that query pass any file with even one level lacking `b`. This design avoids that bug.

**Override — the [`deepest-tag`](../src/boolean/operands/tag.nix) operand** matches `faceted-match` against `sundry.attrs.merge.override tag-list` instead of `concat`. Because `tag-list` is ordered root→file, override keeps each key's value from the **deepest level that declares it**: deeper levels override shallower ones. `tag` and `deepest-tag` share one `match-base` that differs only in the merge function. Use `deepest-tag` when a shallower level should *lose* to a deeper one instead of being unioned with it. One example is co-location tags: `desktop{modules:user}/hyprland{modules:system}/x.nix` must resolve `modules` to `system` alone, not `["user" "system"]`. A union would double-import into both the system and Home-Manager module sets.

The two operands agree on **presence** and differ only in **value**. A key present on *any* level is present in both the concat and the override set, so `deepest-tag { k = []; }` ≡ `tag { k = []; }`. Keep presence queries (`{ k = []; }`) on `tag`, and use `deepest-tag` to discriminate values.

`select-by-tag` takes an `expr-fn` over [boolean.expr](../src/boolean/expr.nix) operands, so disjunction and negation are simply `||` and `!`:

```nix
select-by-tag (e: with e; tag { hosts = host.name; } || !(tag { hosts = []; })) dir   # this host OR untagged
```

The same `expr-fn` serves as the `matches` axis of the ternary [filter-within-tag](../src/vfs/tree/filter.nix) / `walk-within-tag` / `reform-within-tag`, which restrict a transform to tag-matched files. Unmatched files stay at their original paths. Rebuilding still follows the empty-branch behavior described in [gotchas.md](gotchas.md#rebuilding-traversals-lose-traversable-empty-attrsets).

**Position — [get-tag-pos.nix](../src/vfs/file/get-tag-pos.nix)** runs `findFirst` per level. It binds each level as a singleton `tag-list` (`[level]`, whose merge is the level itself) and returns the zero-based index of the **first level** whose tag-set matches the expression, or `-1`. Because it is positional, its match is per-level by definition.

## Expression binding

[`sundry.boolean.expr`](../src/boolean/expr.nix) is not an expression parser. It traverses `sundry.boolean.operands`, replaces every operand function with that function pre-applied to one `bound` value, and passes the resulting operand attrset to `expr-fn`:

```nix
sundry.boolean.expr
  (e: with e; tag { a = "1"; } && !(deepest-tag { b = "2"; }))
  file.tag-list
```

An operand therefore has the unbound contract `bound: query: bool`. Adding an operand under `sundry.boolean.operands` makes its bound form available to every `boolean.expr` callback.

## Worked example

File `tag-list = [ { a = "1"; } { b = ["1" "2"]; } ]`, merged `{ a = "1"; b = ["1" "2"]; }`:

| query | result |
|---|---|
| `select-by-tag (e: e.tag { b = "2"; })` | kept — `b` present, `["1" "2"] ∩ ["2"] ≠ ∅` |
| `select-by-tag (e: !(e.tag { a = []; }))` | dropped — `a` present in the merged set (universal absence) |
| `select-by-tag (e: !(e.tag { c = []; }))` | kept — `c` on no level |
| `select-by-tag (e: with e; tag { a = "9"; } || !(tag { c = []; }))` | kept — the second term holds (disjunction) |
| `get-tag-pos (e: e.tag { b = "1"; })` | `1` — first level with a matching `b` |
