{ pkgs ? import <nixpkgs> { } }:

# Development shell for the conversion side only. It deliberately does not provide ROCm:
# conversions run inside the official radiance container through podman, exactly as the
# image was built. See the NixOS notes in README.md before using an AMD GPU with podman.
#
# Uncensoring runs on the host, not in the radiance image, because Heretic needs PyTorch and
# transformers. Nothing is installed into the system or the user profile: scripts/uncensor.sh
# builds a throwaway virtual environment under .tmp/ and installs PyTorch and Heretic there.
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
    python3
    rsync
    stdenv.cc.cc.lib
    unzip
    uv
    xz
    zlib
    zstd
  ];

  shellHook = ''
    # The PyTorch wheels expect a system libstdc++, which NixOS does not expose globally.
    export LD_LIBRARY_PATH=${pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib pkgs.zlib ]}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
    export CURL_CA_BUNDLE="$SSL_CERT_FILE"
    export RADIANCE_IMAGE="''${RADIANCE_IMAGE:-docker.io/stilldeadcode/radiance:2.6.0}"
    export HERETIC_VENV="''${HERETIC_VENV:-$PWD/.tmp/heretic-venv}"
    case ":$PATH:" in
      *":$HERETIC_VENV/bin:"*) ;;
      *) export PATH="$HERETIC_VENV/bin:$PATH" ;;
    esac
    echo "radiance model-build shell"
    echo "  image: $RADIANCE_IMAGE"
    echo "  podman: $(podman --version 2>/dev/null || echo 'not found')"
    echo "  python: $(python3 --version 2>&1)"
    if [ -x "$HERETIC_VENV/bin/heretic" ]; then
      echo "  heretic: $(heretic --version 2>/dev/null || echo present) ($HERETIC_VENV)"
    else
      echo "  heretic: not set up, run ./scripts/uncensor.sh --setup"
    fi
    echo "  try:   ./scripts/build-model.sh --list"
  '';
}
