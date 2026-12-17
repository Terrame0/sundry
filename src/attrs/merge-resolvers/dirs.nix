{
  lib,
  sundry,
  ...
}: rec {
  dirs = resolve-next: path: acc-value: value: let
    nodes-are-files = map (sundry.vfs.node.halt path) [value acc-value];
  in
    # -- first we handle a file/file collision (both are files)
    if lib.all lib.id nodes-are-files
    then resolve-next path acc-value value
    # -- then, with file/file handled, 'any' distinguishes a file/dir collision
    # - (one is a file, one is a directory) from dir/dir
    else if lib.any lib.id nodes-are-files
    then throw "there is a directory to file collision at ${sundry.str.pretty path}"
    else sundry.attrs.merge-with (next-path: dirs resolve-next (path ++ next-path)) [acc-value value];

  tests = {
    dir-dir = [
      # -- both are directories
      (sundry.attrs.merge.dirs.override [
        {
          A = {
            B = {
              text = "b";
              origin = "/A/B";
            };
          };
        }
        {
          A = {
            C = {
              text = "c";
              origin = "/A/C";
            };
          };
        }
      ])
      {
        A = {
          B = {
            origin = "/A/B";
            text = "b";
          };
          C = {
            origin = "/A/C";
            text = "c";
          };
        };
      }
    ];
    file-file = [
      # -- both are files
      (sundry.attrs.merge.dirs.override [
        {
          A = {
            text = "old";
            origin = "/A";
          };
        }
        {
          A = {
            text = "new";
          };
        }
      ])
      {
        A = {
          text = "new";
        };
      }
    ];
    invalid-node = [
      # -- one node is invalid
      (sundry.does-throw (sundry.attrs.merge.dirs.override [
        {
          A = {
            unexpected-attribute = "abc";
          };
        }
        {
          A = {
            text = "new";
          };
        }
      ]))
      true
    ];
    dir-file-collision = [
      # -- directory to file collision
      (sundry.does-throw (sundry.attrs.merge.dirs.override [
        {
          A = {
            text = "a";
            origin = "/A";
          };
        }
        {
          A = {
            B = {
              text = "b";
              origin = "/A/B";
            };
          };
        }
      ]))
      true
    ];
    passes-through-unique-malformed = [
      # -- only colliding keys are inspected and a unique branch is left alone
      (sundry.attrs.merge.dirs.override [
        {A = {junk = 1;};}
        {B = {text = "b";};}
      ])
      {
        A = {junk = 1;};
        B = {text = "b";};
      }
    ];
  };
}
