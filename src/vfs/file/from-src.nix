{
  sundry,
  fixtures-dir,
  ...
}: rec {
  from-src = fs-path: let
    type = builtins.readFileType fs-path;
  in
    if type == "regular"
    then {origin = fs-path;}
    else throw "vfs.file.from-src: file '${fs-path}' is of unsupported type '${type}'";

  tests = {
    valid-file = [(sundry.vfs.node.is-file (from-src (fixtures-dir + "/vfs-test-dir/test-files/A.txt"))) true];
    throws-on-symlink = [(sundry.does-throw (from-src (fixtures-dir + "/vfs-test-dir/symlinks/B"))) true];
    throws-on-directory = [(sundry.does-throw (from-src (fixtures-dir + "/vfs-test-dir/test-files"))) true];
  };
}
