{ pkgs }:
pkgs.runCommand "mwo-helpers" { nativeBuildInputs = [ pkgs.mono ]; } ''
  mkdir -p $out/bin
  mcs -out:$out/bin/winemodes.exe ${./winemodes.cs}
  mcs -out:$out/bin/handshake.exe -r:System.Core ${./handshake.cs}
''
