{ pkgs ? import <nixpkgs> { } }:

# Development shell for the conversion side only. It deliberately does not provide ROCm:
# conversions run inside the official radiance container through podman, exactly as the
# image was built. See the NixOS notes in README.md before using an AMD GPU with podman.
pkgs.mkShell {
  packages = with pkgs; [
    bash
    coreutils
    curl
    diffutils
    findutils
    gawk
    git
    git-lfs
    gnugrep
    gnutar
    gnused
    huggingface-cli
    jq
    openssh
    openssl
    podman
    rsync
    unzip
    xz
    zstd
  ];

  shellHook = ''
    export SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
    export CURL_CA_BUNDLE="$SSL_CERT_FILE"
    export RADIANCE_IMAGE="''${RADIANCE_IMAGE:-docker.io/stilldeadcode/radiance:2.5.0}"
    echo "radiance model-build shell"
    echo "  image: $RADIANCE_IMAGE"
    echo "  podman: $(podman --version 2>/dev/null || echo 'not found')"
    echo "  try:   ./scripts/build-model.sh --list"
  '';
}
