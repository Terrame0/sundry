{
  sundry,
  fixtures-dir,
  ...
}: rec {
  readable = file:
  # -- if a directory has a 'text' attribute it'll return true so we check if it is a file
    sundry.vfs.node.is.file file
    && (file ? text || builtins.readFileType file.origin == "regular");

  tests = {
    authored = [(readable {text = "...";}) true];
    regular-origin = [
      (readable {origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";})
      true
    ];
    symlink-origin = [
      (readable {origin = fixtures-dir + "/vfs-test-dir/symlinks/B";})
      false
    ];
    directory-origin = [
      (readable {origin = fixtures-dir + "/vfs-test-dir/test-files";})
      false
    ];
    directory = [(readable {A = {};}) false];
    empty = [(readable {}) false];
  };
}
