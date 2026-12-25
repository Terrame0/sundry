{
  sundry,
  lib,
  fixtures-dir,
  ...
}: rec {
  load-nix-with = fn:
    sundry.vfs.tree.walk
    (path: file: let
      expr =
        # -- traversed nodes are guaranteed to be files so we don't check that
        if sundry.vfs.file.is.importable file
        then import file.origin
        else throw "vfs.tree.load-nix: file '${sundry.vfs.path.get.str path}' is not importable";
    in
      file // {expr = fn path file expr;});

  load-nix =
    load-nix-with
    (_: _: expr: expr);

  tests = let
    nix-tree = sundry.vfs.tree.from-src (fixtures-dir + "/vfs-test-dir/nix");
    loadable-tree =
      sundry.vfs.tree.filter
      (path: _: lib.last path != "D-throws.nix")
      nix-tree;
    symlink-tree =
      sundry.vfs.tree.place ["bad.nix"]
      {origin = fixtures-dir + "/vfs-test-dir/symlinks/B";};
    authored-tree =
      sundry.vfs.tree.place ["authored.nix"]
      (sundry.vfs.file.from-text "import 'bad'");
  in {
    loadable-paths = [
      (lib.pipe loadable-tree [
        (load-nix-with (path: _: expr: expr path))
        (sundry.vfs.tree.collapse (path: file: file.expr))
      ])
      [{a = ["A.nix"];} {b = ["B.nix"];} {c = ["C.txt"];}]
    ];
    lazy-load = [(sundry.does-throw-whnf (load-nix nix-tree)) false];
    throws-on-d-throws = [(sundry.does-throw ((load-nix nix-tree)."D-throws.nix".expr)) true];
    throws-on-unimportable = [(sundry.does-throw ((load-nix symlink-tree)."bad.nix".expr)) true];
    throws-on-authored = [(sundry.does-throw ((load-nix authored-tree)."authored.nix".expr)) true];
  };
}
