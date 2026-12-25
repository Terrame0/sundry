args: let
  impure-pkgs-test = builtins.tryEval (import <nixpkgs> {});
  impure-pkgs = impure-pkgs-test.value;
  has-nixpkgs = impure-pkgs-test.success;
in rec {
  pkgs =
    if args ? pkgs
    then args.pkgs
    else if has-nixpkgs
    then builtins.warn "using system 'nixpkgs' in impure evaluation mode" impure-pkgs
    else throw "attribute 'pkgs' missing, pass 'pkgs' to the library import statement";
  lib = args.lib or pkgs.lib;
  config-override = args.config or {};
}
