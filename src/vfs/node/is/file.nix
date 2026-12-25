{
  lib,
  sundry,
  ...
}: rec {
  file = node: let
    text = node.text or null;
    origin = node.origin or null;
  in
    lib.any (sundry.apply [origin]) (with lib; [isPath isString isDerivation])
    || lib.isString text;

  tests = {
    text = [(file {text = "...";}) true];
    path-origin = [(file {origin = ./file.nix;}) true];
    string-origin = [(file {origin = "...";}) true];
    derivation-origin = [(file {origin = {type = "derivation";};}) true];
    lazy-expr = [
      (file {
        origin = "...";
        expr = throw "expr was forced";
      })
      true
    ];
    lazy-text = [
      (file {
        origin = "...";
        text = throw "text was forced";
      })
      true
    ];
    unknown-attr = [(file {expr = 10;}) false];
    nested-dir = [(file {file = {text = "...";};}) false];
    non-string-text = [(file {text = {};}) false];
  };
}
