# Test data naming convention

A character-class scheme for test data (fixture paths, inline attrsets, string literals) so the reader can tell at a glance which letter plays which role.

## Roles

| Role | Symbols | Example |
|---|---|---|
| Labels / file names / identifiers | uppercase letters from `A` | file `A.txt`, attrset key `A`, content placeholder `"ABC"` |
| Fixture directory name | `=` | nested directories: `=/=/E.ini` |
| Annotation keys | lowercase letters from `a` | tag key `{a:1}` |
| Annotation values | digits from `1` | tag value `{a:1}` |
| Semantic words (carry domain meaning) | unchanged | `"first"`, `"second"`, `name`, `deps` |
| Numbers, literals outside the scheme | unchanged | `[1 2 3]`, `"/"`, `"["` |

Lambda parameters (`acc`, `i`, `x` in [src/for.nix](../src/for.nix), [src/while.nix](../src/while.nix)) are not test data. They describe a role inside the function, so they stay lowercase.

## VFS fixtures

The on-disk fixture at [test-fixtures/vfs-test-dir/tags/](../test-fixtures/vfs-test-dir/tags/) is the canonical example:

```
A{a:1}
B{a:2,3}
C{a:1}{b:1}
D{a}{b:}
E
={a:1}/F{a:2}
={a:1}/={b:1}/G{b:2}
={a:1}/={b:1}/={c:1}/H{c:2}
={b:1}/I{c:1}
```

Reading any fixture path is mechanical: uppercase means a file, `=` means a directory step, and braces mark a tag annotation. `=` has no VFS syntax role. It is an ordinary segment name chosen to make anonymous fixture depth visible. `/` is the actual path separator. [tag-resolution.md](tag-resolution.md) defines the annotation forms, including key-only and empty-value tags.

[test-fixtures/vfs-test-dir/symlinks/](../test-fixtures/vfs-test-dir/symlinks/) holds a regular file `A` and a link `B -> A`. Both `file.from-src` and `tree.from-src` preserve the link as an `origin`; this fixture is used by tests that assert link preservation and rejection at read/import boundaries. Do not place it under a directory that another test ingests wholesale, since the link would appear in that tree.

[test-fixtures/vfs-test-dir/binary/](../test-fixtures/vfs-test-dir/binary/) holds `A` with a NUL byte. It exists to prove that ingest classifies without reading. A deep `does-throw` on the result stays `false` only because no branch calls `readFile`.

File extensions (`.txt`, `.ini`, `.scss`) are allowed when a test needs to distinguish them. See [test-fixtures/vfs-test-dir/filtering/](../test-fixtures/vfs-test-dir/filtering/), where the filter predicate keys off `.txt` vs. `.ini`. File contents are out of scope: usually `contents of <NAME>`, but tests that match against a specific value (e.g. `override` in `=/=/E.ini`) deviate freely.

### Sort-order caveat

`=` has ASCII codepoint 61, and uppercase letters start at 65. Nix sorts attribute names lexicographically, so in a `collapse` traversal, `=`-prefixed (directory) entries are visited **before** any sibling file. Assertions about traversal order must account for this.

## Inline tests

In `tests = { ... }` blocks across `src/`, the same scheme applies to test names, attrset keys, and string-content placeholders. [src/attrs/compare.nix](../src/attrs/compare.nix) is the representative example: both keys (`A`, `B`, `C`) and string values (`"A"`, `"B.C.D"`) follow the convention together. Multi-letter groups separated by `.` or `-` are uppercased per letter: `"B.C.D"`, `A-M`.
