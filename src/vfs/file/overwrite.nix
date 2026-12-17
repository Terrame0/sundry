{
  sundry,
  ...
}: rec {
  overwrite = lhs: rhs:
    (removeAttrs lhs ["text" "origin" "expr"]) // rhs;

  tests = {
    replaces-text-keeps-tags = [
      (overwrite {
          text = "old";
          tag-list = [{kind = "json";}];
        } {
          text = "new";
        })
      {
        text = "new";
        tag-list = [{kind = "json";}];
      }
    ];
    replaces-origin-keeps-tags = [
      (overwrite {
          origin = "/old";
          tag-list = [{kind = "json";}];
        } {
          origin = "/new";
        })
      {
        origin = "/new";
        tag-list = [{kind = "json";}];
      }
    ];
    drops-stale-origin-and-expr = [
      (overwrite {
          origin = "/old";
          expr = "old-expr";
          tag-list = [];
        } {
          text = "new";
        })
      {
        text = "new";
        tag-list = [];
      }
    ];
    preserves-free-fields = [
      (overwrite {
          text = "old";
          custom = {a = 1;};
          tag-list = [];
        } {
          text = "new";
        })
      {
        text = "new";
        custom = {a = 1;};
        tag-list = [];
      }
    ];
    rhs-wins-on-metadata = [
      (overwrite {
          text = "old";
          custom = "old";
          tag-list = [{a = "1";}];
        } {
          text = "new";
          custom = "new";
          tag-list = [{b = "2";}];
        })
      {
        text = "new";
        custom = "new";
        tag-list = [{b = "2";}];
      }
    ];
    empty-lhs = [
      (overwrite {} {text = "new";})
      {text = "new";}
    ];
    lazy-rhs-payload = [
      (sundry.does-throw-whnf
        (overwrite {tag-list = [];} {text = throw "rhs text was forced";}))
      false
    ];
    lazy-discarded-lhs-payload = [
      (sundry.does-throw-whnf
        (overwrite {
            text = throw "lhs text was forced";
            expr = throw "lhs expr was forced";
          } {
            text = "new";
          }))
      false
    ];
  };
}
