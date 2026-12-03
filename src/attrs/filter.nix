{
  lib,
  sundry,
  ...
}: rec {
  filter-matched-until = matches: halt: fn: (sundry.attrs.reform-matched-until
    matches
    halt
    (path: value: {
      inherit path;
      inherit value;
      omit = !(fn path value);
    }));
  filter-until = filter-matched-until (path: value: true);
  filter-matched = lib.flip filter-matched-until (path: value: false);
  filter = filter-until (path: value: false);
  filter-shallow = filter-until (path: value: true);
  filter-matched-shallow = lib.flip filter-matched-until (path: value: true);

  tests = let
    attrs = {
      A = 0;
      B = 1;
      C = {D = 2;};
      E = {F = {G = 0;};};
    };
  in {
    matched-until = [
      (filter-matched-until
        (path: value: value != 0)
        (path: value: lib.length path > 1)
        (path: value: value != 1)
        attrs)
      {
        A = 0;
        C = {D = 2;};
        E = {F = {G = 0;};};
      }
    ];
    matched = [
      (filter-matched
        (path: value: value != 0)
        (path: value: false)
        attrs)
      {
        A = 0;
        E = {F = {G = 0;};};
      }
    ];
    until = [
      (filter-until
        (path: value: lib.length path > 1)
        (path: value: value != 0)
        attrs)
      {
        B = 1;
        C = {D = 2;};
        E = {F = {G = 0;};};
      }
    ];
    all = [
      (filter
        (path: value: value != 0)
        attrs)
      {
        B = 1;
        C = {D = 2;};
      }
    ];
    shallow = [
      (filter-shallow
        (path: value: value != 1)
        attrs)
      {
        A = 0;
        C = {D = 2;};
        E = {F = {G = 0;};};
      }
    ];
    matched-shallow = [
      (filter-matched-shallow
        (path: value: lib.isAttrs value)
        (path: value: false)
        attrs)
      {
        A = 0;
        B = 1;
      }
    ];
  };
}
