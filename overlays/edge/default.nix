# staging area for packages that need to ride ahead of nixpkgs
final: prev: {
  # https://github.com/ghostty-org/ghostty/issues/13604
  ghostty = prev.ghostty.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./ghostty-mode-2031.patch ];
  });

  headscale = prev.headscale.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./headscale-control-dial-plan.patch ];

    # nixpkgs only tests cmd/headscale.
    postCheck = (old.postCheck or "") + ''
      go test -p "$NIX_BUILD_CORES" -short -run '^TestControlDial' ./hscontrol/types ./hscontrol/mapper
    '';
  });
}
