{
  sundry,
  fixtures-dir,
  ...
}: rec {
  importable = file:
    sundry.vfs.file.is.opaque file
    && builtins.readFileType file.origin == "regular";

  tests = {
    path-origin = [(importable {origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";}) true];
    string-origin = [
      (importable {origin = "${toString fixtures-dir}/vfs-test-dir/test-files/A.txt";})
      true
    ];
    symlink-origin = [
      (importable {origin = fixtures-dir + "/vfs-test-dir/symlinks/B";})
      false
    ];
    directory-origin = [
      (importable {origin = fixtures-dir + "/vfs-test-dir/test-files";})
      false
    ];
    authored = [(importable {text = "...";}) false];
    authored-with-origin = [
      (importable {
        text = "...";
        origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";
      })
      false
    ];
    directory = [(importable {A = {};}) false];
    empty = [(importable {}) false];
  };
}
