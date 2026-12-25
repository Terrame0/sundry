{sundry, ...}: rec {
  opaque = file:
  # -- will return true on a directory so we check if it is a file
    sundry.vfs.node.is.file file && !(file ? text);

  tests = {
    path-origin = [(opaque {origin = ./opaque.nix;}) true];
    string-origin = [(opaque {origin = "...";}) true];
    derivation-origin = [(opaque {origin = {type = "derivation";};}) true];
    keeps-metadata = [
      (opaque {
        origin = "...";
        tag-list = [];
      })
      true
    ];
    lazy-expr = [
      (opaque {
        origin = "...";
        expr = throw "expr was forced";
      })
      true
    ];
    authored = [(opaque {text = "...";}) false];
    authored-with-origin = [
      (opaque {
        origin = "...";
        text = "...";
      })
      false
    ];
    lazy-text = [
      (sundry.does-throw-whnf
        (opaque {
          origin = "...";
          text = throw "text was forced";
        }))
      false
    ];
    directory = [(opaque {A = {};}) false];
    empty-directory = [(opaque {}) false];
    non-string-text = [(opaque {text = {};}) false];
    non-attrs = [(opaque 10) false];
  };
}
