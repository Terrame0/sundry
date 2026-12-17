{
  sundry,
  lib,
  ...
}: rec {
  place = path: payload:
    if path == []
    then throw "vfs.tree.place: the path must not be empty"
    else lib.setAttrByPath (sundry.vfs.path.validate path) payload;

  tests = {
    single-level = [
      (place ["A.txt"] {text = "contents of A.txt";})
      {
        "A.txt" = {
          text = "contents of A.txt";
        };
      }
    ];
    nested-path = [
      (place ["A" "B.txt"] {text = "contents of B.txt";})
      {
        A = {
          "B.txt" = {
            text = "contents of B.txt";
          };
        };
      }
    ];
    subtree = [
      (place ["A"] {
        "B.txt" = {
          text = "contents of B.txt";
        };
      })
      {
        A = {
          "B.txt" = {
            text = "contents of B.txt";
          };
        };
      }
    ];
    empty-directory = [
      (place ["A"] {})
      {
        A = {};
      }
    ];
    throws-on-empty-path = [(sundry.does-throw (place [] {text = "A";})) true];
    throws-on-invalid-segment = [
      (sundry.does-throw (place ["A" "B/C"] {text = "A";}))
      true
    ];
    lazy-payload = [
      (sundry.does-throw-whnf (place ["A.txt"] (throw "payload was forced")))
      false
    ];
  };
}
