{
  sundry,
  fixtures-dir,
  ...
}: rec {
  from-src = fs-path: {origin = fs-path;};

  tests = {
    valid-file = [(sundry.vfs.node.is.file (from-src (fixtures-dir + "/vfs-test-dir/test-files/A.txt"))) true];
    accepts-symlink = [
      (from-src (fixtures-dir + "/vfs-test-dir/symlinks/B")).origin
      (fixtures-dir + "/vfs-test-dir/symlinks/B")
    ];
    lazy-path = [(sundry.does-throw-whnf (from-src (throw "fs-path was forced"))) false];
  };
}
