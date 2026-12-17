{
  lib,
  sundry,
  ...
}: rec {
  is-file = node: let
    text = node.text or null;
    origin = node.origin or null;
  in
    lib.any (sundry.apply [origin]) (with lib; [isPath isString isDerivation])
    || lib.isString text;

  tests = {
    text = [(is-file {text = "...";}) true];
    path-origin = [(is-file {origin = ./is-file.nix;}) true];
    string-origin = [(is-file {origin = "...";}) true];
    # -- a materialized file drops 'text' and downstream stages may re-point
    # - 'origin' at a derivation, so a derivation-only node is still a file
    derivation-origin = [(is-file {origin = {type = "derivation";};}) true];
    lazy-expr = [
      (is-file {
        origin = "...";
        expr = throw "expr was forced";
      })
      true
    ];
    lazy-text = [
      (is-file {
        origin = "...";
        text = throw "text was forced";
      })
      true
    ];
    unknown-attr = [(is-file {expr = 10;}) false];
    nested-dir = [(is-file {file = {text = "...";};}) false];
    non-string-text = [(is-file {text = {};}) false];
  };
}
