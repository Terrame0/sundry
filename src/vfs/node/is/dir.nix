{
  sundry,
  lib,
  ...
}: rec {
  dir = node:
    !sundry.vfs.node.is.file node # -- to avoid forcing evaluation of lazy file payloads
    && lib.isAttrs node
    && lib.all (attrs: lib.isAttrs attrs.value) (lib.attrsToList node);

  tests = {
    nested-attrs = [(dir {a = {};}) true];
    empty = [(dir {}) true];
    scalar-child = [(dir {a = 10;}) false];
    text-attrset = [(dir {text = {};}) true];
    lazy-expr = [
      (dir {
        origin = "...";
        expr = throw "expr was forced";
      })
      false
    ];
  };
}
