# Authoring functions

How to *build* a function once [module-layout.md](module-layout.md) has established where it lives. These implementation habits keep `sundry.*` small and composable.

## Compose existing `sundry` primitives before hand-rolling

Before writing code that splits, diffs, merges, or loops over a structure, look for an existing `sundry.*` function. The library is designed to compose with itself.

`compare` returns `{ matched, missing, extra }` for two attrsets. [`faceted-match`](../src/vfs/tag/faceted-match.nix) derives presence and value checks from that result instead of traversing both sets again. Reach for [compare](../src/attrs/compare.nix), [merge](../src/attrs/merge-fns.nix), [switch](../src/switch.nix), [range](../src/range.nix), [list.contains](../src/list/contains.nix), [list.intersect](../src/list/intersect.nix) rather than re-deriving them inline.

A pile of small single-use `let` helpers that filter, index, or diff a structure usually means a primitive is being rebuilt by hand.

## Pipe a visible chain

When a value flows through more than one call, write it as a `lib.pipe` instead of nested application. Nested calls read inside-out and force the reader to match parentheses. A pipe reads top-to-bottom in evaluation order. The threshold is low: two nested calls, each with its own arguments, already justify a pipe.

[resolve-tags.nix](../src/vfs/tree/resolve-tags.nix), [validate.nix](../src/attrs/validate.nix), and [str/trim.nix](../src/str/trim.nix) already use this chain style instead of nesting calls inside-out.

## One condition, derive the rest

When two functions ask the same question in different shapes ("does it hold?" vs. "where does it hold?"), write the predicate once and derive the others from it.

[src/vfs/file/get-tag-pos.nix](../src/vfs/file/get-tag-pos.nix) is `findFirst` over [boolean.expr](../src/boolean/expr.nix): the position is the index where the expr first holds. It shares the [`tag`](../src/boolean/operands/tag.nix) operand with [filter-within-tag](../src/vfs/tree/filter.nix) instead of keeping a second copy of the matching logic.

The codebase has a naming convention for the general/specialized split. The fully parameterized function takes a `-base` suffix, kept private in `let`, or a `-matched-until` / `-until` suffix that is public and exposes the predicate, the stop condition, or both. The everyday function is that base with the common arguments pre-applied. [trim-left / trim-right](../src/str/trim.nix) are `trim-base` with the has/remove fns fixed. [compare / compare-until / compare-shallow](../src/attrs/compare.nix) fix, expose, or pin the halt condition. The attrset traversal variants and their predicate contracts are documented in [attrs-traversal.md](attrs-traversal.md). Write the general function and derive its specializations by partial application or argument composition. Never copy the body.

Forking the logic per consumer, with a separate predicate for filtering and another for positioning, is the anti-pattern: the two copies drift.

## Pick the simplest model the real call sites need

Implement the one model the actual callers require and do not branch for speculative edge semantics, such as spread vs. joint keys or a sentinel for an undefined case. Keep the single-set predicate [`faceted-match`](../src/vfs/tag/faceted-match.nix) uniform. The higher-level `tag`, `deepest-tag`, and `get-tag-pos` operations choose how path levels are combined. Their exact contracts live in [tag-matching.md](tag-matching.md).

This applies [testing.md](testing.md)'s "don't invent exotica" rule to implementation as well as tests: an edge case earns a code branch only when a caller exercises it.

## Few meaningful units, not many fragments

Prefer a small number of named pieces at a meaningful level of abstraction over many one-line fragments. A high helper count is a smell, not a virtue. A large `let` block usually points back to the first rule, a primitive rebuilt by hand, or to one idea split across several bindings.

Whether a helper that *does* survive belongs in this namespace is a separate question, covered in [module-layout.md](module-layout.md).
