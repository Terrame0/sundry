{
  sundry,
  fixtures-dir,
  lib,
  ...
}: {
  reform =
    sundry.attrs.reform-until
    sundry.vfs.node.halt;

  reform-within-tag = expr-fn:
    sundry.attrs.reform-matched-until
    (path: file: sundry.boolean.expr expr-fn file.tag-list)
    sundry.vfs.node.halt;

  tests = let
    fixture-tree = sundry.vfs.tree.from-src (fixtures-dir + "/vfs-test-dir/test-files");
    tags-tree = lib.pipe (fixtures-dir + "/vfs-test-dir/tags") [
      sundry.vfs.tree.from-src
      sundry.vfs.tree.resolve-tags
    ];
  in {
    reformed-fixture = [
      (sundry.vfs.tree.reform (path: file: {
          path = [(lib.last path)];
          value = {
            path = sundry.vfs.path.get.str path;
            text = "reformed ${sundry.vfs.file.read file}";
          };
        })
        fixture-tree)
      {
        "A.txt" = {
          text = "reformed contents of A.txt";
          path = "A.txt";
        };
        "B.txt" = {
          text = "reformed contents of B.txt";
          path = "B.txt";
        };
        "C.txt" = {
          text = "reformed contents of C.txt";
          path = "=/C.txt";
        };
      }
    ];
    within-tag = [
      (sundry.vfs.tree.collapse
        (path: file: sundry.vfs.file.read file)
        (sundry.vfs.tree.reform-within-tag
          (e: with e; tag {b = "1";})
          (path: file: {
            path = [(lib.last path)];
            value = file // {text = "reformed ${sundry.vfs.file.read file}";};
          })
          tags-tree))
      [
        "contents of F"
        "contents of A"
        "contents of B"
        "reformed contents of C"
        "contents of D"
        "contents of E"
        "reformed contents of G"
        "reformed contents of H"
        "reformed contents of I"
      ]
    ];
    malformed-file = [
      (sundry.does-throw
        (sundry.vfs.tree.reform
          (path: file: {
            path = [(lib.last path)];
            value = file;
          })
          {A = {junk = "abc";};}))
      true
    ];
  };
}
