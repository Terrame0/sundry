{
  sundry,
  lib,
  ...
}: rec {
  insert = path: payload: target:
    lib.pipe payload [
      (sundry.vfs.tree.place path)
      (sundry.vfs.tree.merge target)
    ];

  tests = {
    into-empty = [
      (insert ["A.txt"] {text = "A";} {})
      {
        "A.txt" = {
          text = "A";
        };
      }
    ];
    nested-into-empty = [
      (insert ["A" "B.txt"] {text = "B";} {})
      {
        A = {
          "B.txt" = {
            text = "B";
          };
        };
      }
    ];
    disjoint-sibling = [
      (insert ["A" "B.txt"] {text = "B";} {
        A = {
          "C.txt" = {
            text = "C";
          };
        };
      })
      {
        A = {
          "B.txt" = {
            text = "B";
          };
          "C.txt" = {
            text = "C";
          };
        };
      }
    ];
    subtree-at-root = [
      (insert ["A"] {
          "B.txt" = {
            text = "B";
          };
        }
        {
          "C.txt" = {
            text = "C";
          };
        })
      {
        A = {
          "B.txt" = {
            text = "B";
          };
        };
        "C.txt" = {
          text = "C";
        };
      }
    ];
    into-empty-directory = [
      (insert ["A" "B.txt"] {text = "B";} {
        A = {};
      })
      {
        A = {
          "B.txt" = {
            text = "B";
          };
        };
      }
    ];
    throws-on-file-collision = [
      (sundry.does-throw (insert ["A.txt"] {text = "B";} {
        "A.txt" = {
          text = "A";
        };
      }))
      true
    ];
    throws-on-file-over-directory = [
      (sundry.does-throw (insert ["A"] {text = "A";} {
        A = {
          "B.txt" = {
            text = "B";
          };
        };
      }))
      true
    ];
    throws-on-directory-over-file = [
      (sundry.does-throw (insert ["A"] {
          "B.txt" = {
            text = "B";
          };
        }
        {
          A = {
            text = "A";
          };
        }))
      true
    ];
    throws-on-file-ancestor = [
      (sundry.does-throw (insert ["A" "B.txt"] {text = "B";} {
        A = {
          text = "A";
        };
      }))
      true
    ];
    lazy-payload = [
      (sundry.does-throw-whnf
        (insert ["A.txt"] (throw "payload was forced") {}))
      false
    ];
  };
}
