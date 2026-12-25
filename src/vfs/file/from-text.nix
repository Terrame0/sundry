{sundry, ...}: rec {
  from-text = text: {inherit text;};
  tests = {
    valid-file = [(sundry.vfs.node.is.file (from-text "contents of A.txt")) true];
    lazy-text = [(sundry.does-throw-whnf (from-text (throw "text was forced"))) false];
  };
}
