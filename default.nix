args: let
  impure-pkgs-test = builtins.tryEval (import <nixpkgs> {});
  impure-pkgs = impure-pkgs-test.value;
  is-impure = impure-pkgs-test.success;
  pkgs =
    if args ? pkgs
    then args.pkgs
    else if is-impure
    then impure-pkgs
    else abort "attribute 'pkgs' missing, pass 'pkgs' to the library import statement";
  lib =
    if args ? pkgs
    then args.pkgs.lib
    else if args ? lib
    then args.lib
    else if is-impure
    then impure-pkgs.lib
    else abort "attribute 'lib' missing, pass 'pkgs' or 'lib' to the library import statement";
  config-override = args.config or {};
in
  (import ./assembly.nix {inherit pkgs lib config-override;}).sundry
