{ upstream }:
upstream.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [
    ./t3-0.1.5-compatibility.patch
    ./t3-0.1.10-compatibility.patch
    ./reboot-stable-checkout-fingerprint.patch
  ];
})
