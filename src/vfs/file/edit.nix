{
  lib,
  sundry,
  fixtures-dir,
  ...
}: rec {
  edit = fn: file: sundry.vfs.file.overwrite file {text = fn (sundry.vfs.file.read file);};

  tests = {
    transforms-text = [(edit (text: text + "!") {text = "ABC";}).text "ABC!"];
    drops-origin = [
      (lib.hasAttr
        "origin"
        (edit (text: text + "!") {origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";}))
      false
    ];
    drops-stale-origin = [
      (lib.hasAttr
        "origin"
        (edit (text: text + "!") {
          text = "ABC";
          origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";
        }))
      false
    ];
    keeps-metadata = [
      (edit (text: text) {
        text = "ABC";
        tag-list = [{a = "1";}];
      }).tag-list
      [{a = "1";}]
    ];
    authored-wins-over-origin = [
      (edit (text: text) {
        text = "ABC";
        origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";
      }).text
      "ABC"
    ];
    authors-opaque-file = [
      (edit (text: text + "!") {origin = fixtures-dir + "/vfs-test-dir/test-files/A.txt";}).text
      "contents of A.txt!"
    ];
    round-trip = [
      (sundry.vfs.file.read (edit (text: text + "!") {text = "ABC";}))
      "ABC!"
    ];
  };
}
