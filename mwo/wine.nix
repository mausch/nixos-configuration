{ pkgs }:
pkgs.wineWow64Packages.stable.overrideAttrs (old: {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace dlls/ntdll/path.c dlls/ntdll/env.c \
      --replace-fail "if (NtCurrentTeb()->Tib.SubSystemTib)" "if (0 && NtCurrentTeb()->Tib.SubSystemTib)"
    substituteInPlace dlls/kernelbase/loader.c \
      --replace-fail "if (!module && ((win16_tib = NtCurrentTeb()->Tib.SubSystemTib)) && win16_tib->exe_name)" "if (!module && (0 && (win16_tib = NtCurrentTeb()->Tib.SubSystemTib)) && win16_tib->exe_name)"
  '';
})
