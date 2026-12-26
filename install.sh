#!/bin/bash
set -euo pipefail

NVM_VERSION="v0.42.0"
NODE_VERSION="24"
PNPM_VERSION="10"

# Every component, in install order. zsh comes first because oh-my-zsh replaces ~/.zshrc.
COMPONENTS=(zsh github awscli uv claude utils docker k8s terraform azure gcloud node precommit conda ai nvme)

# uv, claude and the uv tools install here
export PATH="$HOME/.local/bin:$PATH"

# Use sudo if available and not root, otherwise run directly
if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
elif command -v sudo &> /dev/null; then
    SUDO="sudo"
else
    echo "Error: This script requires root privileges. Please run as root or install sudo."
    exit 1
fi

# Get current user reliably
CURRENT_USER="${USER:-$(whoami)}"

show_help() {
    echo "Usage: $0 [options...]"
    echo ""
    echo "Options:"
    echo "  all        Install everything"
    echo "  zsh        Install zsh + oh-my-zsh + plugins"
    echo "  github     Install GitHub CLI"
    echo "  awscli     Install AWS CLI v2"
    echo "  uv         Install uv (Python package manager)"
    echo "  claude     Install Claude CLI"
    echo "  utils      Install build-essential, git-lfs, htop, jq, psql, tmux"
    echo "  docker     Install Docker Engine + Compose plugin"
    echo "  k8s        Install kubectl + Helm 3"
    echo "  terraform  Install Terraform"
    echo "  azure      Install Azure CLI"
    echo "  gcloud     Install Google Cloud CLI"
    echo "  node       Install nvm + Node $NODE_VERSION + pnpm $PNPM_VERSION"
    echo "  precommit  Install pre-commit (installs uv if missing)"
    echo "  conda      Install Miniconda"
    echo "  ai         Install codex, pi, fal, prime, mcp-proxy-for-aws-cli (installs uv + node if missing)"
    echo "  nvme       Mount NVMe instance store"
    echo ""
    echo "Example: $0 zsh github claude"
}

apt_install() {
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

# Print the Debian name of this architecture, or fail if it is not supported
deb_arch() {
    local arch
    arch=$(dpkg --print-architecture)
    case $arch in
        amd64|arm64) echo "$arch" ;;
        *)           echo "Unsupported architecture: $arch" >&2; return 1 ;;
    esac
}

install_base() {
    $SUDO apt-get update
    apt_install ca-certificates curl git gnupg unzip
}

install_zsh() {
    echo "Installing zsh..."
    apt_install zsh

    # The oh-my-zsh installer exits 1 if the folder already exists
    if [ -d "$HOME/.oh-my-zsh" ]; then
        echo "oh-my-zsh is already installed, skipping"
    else
        RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    fi

    # zsh-syntax-highlighting must be the last plugin
    local plugin
    local plugin_dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins"
    for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
        if [ ! -d "$plugin_dir/$plugin" ]; then
            git clone "https://github.com/zsh-users/$plugin.git" "$plugin_dir/$plugin"
        fi
        if ! grep -qE "^plugins=\(.*$plugin" ~/.zshrc; then
            sed -i -E "s/^plugins=\((.*)\)\$/plugins=(\1 $plugin)/" ~/.zshrc
        fi
        if ! grep -qE "^plugins=\(.*$plugin" ~/.zshrc; then
            echo "Warning: add '$plugin' to the plugins list in ~/.zshrc manually"
        fi
    done

    # Change default shell to zsh
    $SUDO chsh -s "$(command -v zsh)" "$CURRENT_USER"
    echo "zsh installed!"
}

install_github() {
    echo "Installing GitHub CLI..."
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | $SUDO dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
    $SUDO chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | $SUDO tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    $SUDO apt-get update
    apt_install gh
    if command -v snap &> /dev/null && snap list gh &> /dev/null; then
        echo "Warning: the snap version of gh cannot read /etc/gitconfig, so git commands in it can fail."
        echo "         Remove it with 'sudo snap remove gh'."
    fi
    echo "GitHub CLI installed!"
}

install_awscli() {
    echo "Installing AWS CLI..."
    if aws --version 2>&1 | grep -q '^aws-cli/2'; then
        echo "AWS CLI v2 is already installed, skipping"
        return
    fi
    local arch tmp
    arch=$(uname -m)
    case $arch in
        x86_64|aarch64) ;;
        *) echo "Unsupported architecture: $arch"; return 1 ;;
    esac
    tmp=$(mktemp -d)
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$arch.zip" -o "$tmp/awscliv2.zip"
    unzip -q "$tmp/awscliv2.zip" -d "$tmp"
    $SUDO "$tmp/aws/install" --update
    rm -rf "$tmp"
    echo "AWS CLI installed!"
}

install_uv() {
    echo "Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh
    echo "uv installed!"
}

ensure_uv() {
    if ! command -v uv &> /dev/null; then install_uv; fi
}

install_claude() {
    echo "Installing Claude CLI..."
    curl -fsSL https://claude.ai/install.sh | bash
    echo "Claude CLI installed!"
}

install_utils() {
    echo "Installing utilities..."
    apt_install build-essential git-lfs htop jq postgresql-client tmux
    echo "Utilities installed!"
}

install_docker() {
    echo "Installing Docker..."
    if command -v docker &> /dev/null; then
        echo "Docker is already installed, skipping"
    else
        curl -fsSL https://get.docker.com | $SUDO sh
    fi
    if [ "$CURRENT_USER" != root ]; then
        $SUDO usermod -aG docker "$CURRENT_USER"
    fi
    echo "Docker installed!"
}

install_k8s() {
    echo "Installing kubectl and Helm..."
    local arch version tmp
    arch=$(deb_arch)
    version=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
    tmp=$(mktemp -d)
    curl -fsSL "https://dl.k8s.io/release/$version/bin/linux/$arch/kubectl" -o "$tmp/kubectl"
    echo "$(curl -fsSL "https://dl.k8s.io/release/$version/bin/linux/$arch/kubectl.sha256")  $tmp/kubectl" | sha256sum --check
    $SUDO install -m 0755 "$tmp/kubectl" /usr/local/bin/kubectl
    rm -rf "$tmp"
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    echo "kubectl and Helm installed!"
}

install_terraform() {
    echo "Installing Terraform..."
    local codename
    # shellcheck source=/dev/null
    codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
    curl -fsSL https://apt.releases.hashicorp.com/gpg | $SUDO gpg --batch --yes --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $codename main" | $SUDO tee /etc/apt/sources.list.d/hashicorp.list > /dev/null
    $SUDO apt-get update
    apt_install terraform
    echo "Terraform installed!"
}

install_azure() {
    echo "Installing Azure CLI..."
    if command -v az &> /dev/null; then
        echo "Azure CLI is already installed, skipping"
        return
    fi
    curl -fsSL https://aka.ms/InstallAzureCLIDeb | $SUDO bash
    echo "Azure CLI installed!"
}

install_gcloud() {
    echo "Installing Google Cloud CLI..."
    if command -v gcloud &> /dev/null || [ -d "$HOME/google-cloud-sdk" ]; then
        echo "Google Cloud CLI is already installed, skipping"
        return
    fi
    curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | $SUDO gpg --batch --yes --dearmor -o /usr/share/keyrings/cloud.google.gpg
    echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" | $SUDO tee /etc/apt/sources.list.d/google-cloud-sdk.list > /dev/null
    $SUDO apt-get update
    apt_install google-cloud-cli
    echo "Google Cloud CLI installed!"
}

install_node() {
    echo "Installing nvm, Node $NODE_VERSION and pnpm $PNPM_VERSION..."
    mkdir -p "$HOME/.nvm"
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | NVM_DIR="$HOME/.nvm" PROFILE=/dev/null bash
    # nvm does not support 'set -eu', so run it in its own shell.
    # --no-use: without it, nvm.sh fails if the current folder has an .nvmrc.
    NVM_DIR="$HOME/.nvm" bash -c '
        . "$NVM_DIR/nvm.sh" --no-use
        nvm install "$1" && nvm alias default "$1" && npm install -g "pnpm@$2"
    ' _ "$NODE_VERSION" "$PNPM_VERSION"
    # Make node available to the components that run after this one
    PATH="$(dirname "$(NVM_DIR="$HOME/.nvm" bash -c '. "$NVM_DIR/nvm.sh" --no-use; nvm which default')"):$PATH"
    echo "Node installed!"
}

ensure_node() {
    if ! command -v npm &> /dev/null; then install_node; fi
}

install_precommit() {
    echo "Installing pre-commit..."
    ensure_uv
    uv tool install --upgrade pre-commit
    echo "pre-commit installed!"
}

install_conda() {
    echo "Installing Miniconda..."
    if [ -d "$HOME/miniconda3" ]; then
        echo "Miniconda is already installed, skipping"
        return
    fi
    local tmp
    tmp=$(mktemp -d)
    curl -fsSL "https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-$(uname -m).sh" -o "$tmp/miniconda.sh"
    bash "$tmp/miniconda.sh" -b -p "$HOME/miniconda3"
    rm -rf "$tmp"
    "$HOME/miniconda3/bin/conda" init bash
    if [ -f ~/.zshrc ]; then "$HOME/miniconda3/bin/conda" init zsh; fi
    echo "Miniconda installed!"
}

install_ai() {
    echo "Installing AI tools..."
    ensure_uv
    ensure_node # pi needs node and npm
    local tool
    for tool in fal prime mcp-proxy-for-aws-cli; do
        uv tool install --upgrade "$tool"
    done
    # Both installers ask questions if they find a terminal. pi has no option
    # to prevent this, so setsid runs it without one.
    curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh
    curl -fsSL https://pi.dev/install.sh | setsid --wait sh
    echo "AI tools installed!"
}

install_nvme() {
    echo "Checking for NVMe volumes..."
    if mountpoint -q /mnt; then
        echo "/mnt is already mounted, skipping"
        return
    fi

    local disk signatures
    for disk in $(lsblk -dnpo NAME,TYPE | awk '$2 == "disk" && $1 ~ "^/dev/nvme" {print $1}'); do
        # Skip disks that have partitions or that are in use
        if [ "$(lsblk -nro NAME "$disk" | wc -l)" -ne 1 ] || [ -n "$(lsblk -nro MOUNTPOINT "$disk")" ]; then
            continue
        fi

        # Format only a blank disk. Never format a disk that can contain data.
        signatures=$($SUDO wipefs --noheadings --output TYPE "$disk")
        if [ -z "$signatures" ]; then
            echo "Found blank NVMe device: $disk"
            $SUDO mkfs.ext4 "$disk"
        elif [ "$signatures" = ext4 ]; then
            echo "Found NVMe device with an ext4 filesystem: $disk (not formatting)"
        else
            echo "Skipping $disk: it contains $(echo "$signatures" | xargs)"
            continue
        fi

        $SUDO mkdir -p /mnt
        $SUDO mount "$disk" /mnt
        $SUDO chown "$CURRENT_USER:$(id -gn "$CURRENT_USER")" /mnt
        echo "Mounted $disk at /mnt"
        return
    done
    echo "No usable NVMe device found, skipping"
}

# Add ~/.local/bin and nvm to each shell config file that exists.
# The uv, claude and codex installers do not add ~/.local/bin, because this script already has it on the PATH.
configure_shell() {
    local rc
    for rc in ~/.bashrc ~/.zshrc; do
        if [ ! -f "$rc" ]; then continue; fi
        if [ -d "$HOME/.local/bin" ] && ! grep -qE '^[^#]*\.local/bin' "$rc"; then
            cat >> "$rc" <<'RC'

export PATH="$HOME/.local/bin:$PATH"
RC
        fi
        if [ -s "$HOME/.nvm/nvm.sh" ] && ! grep -qE '^[^#]*NVM_DIR' "$rc"; then
            cat >> "$rc" <<'RC'

# Node (nvm)
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
RC
        fi
    done
}

is_selected() {
    [[ " ${SELECTED[*]} " == *" $1 "* ]]
}

# The script is in functions so that 'curl | bash' reads all of it before it runs.
# If not, a command that reads stdin can consume the remaining lines.
main() {
    if [ $# -eq 0 ]; then
        show_help
        exit 0
    fi

    SELECTED=()
    local arg component
    for arg in "$@"; do
        case $arg in
            all)       SELECTED=("${COMPONENTS[@]}") ;;
            -h|--help) show_help; exit 0 ;;
            *)
                if [[ " ${COMPONENTS[*]} " != *" $arg "* ]]; then
                    echo "Unknown option: $arg"
                    show_help
                    exit 1
                fi
                SELECTED+=("$arg")
                ;;
        esac
    done

    install_base
    for component in "${COMPONENTS[@]}"; do
        if is_selected "$component"; then "install_$component"; fi
    done
    configure_shell

    echo ""
    echo "========================================"
    echo "Installation complete!"
    echo "========================================"
    echo ""
    echo "Completed:"
    for component in "${COMPONENTS[@]}"; do
        if is_selected "$component"; then echo "  - $component"; fi
    done
    echo ""
    echo "Next steps:"
    if is_selected zsh; then echo "  - Run 'exec zsh' or restart terminal to use zsh"; fi
    if is_selected github; then echo "  - Run 'gh auth login' to authenticate with GitHub"; fi
    if is_selected awscli; then echo "  - Run 'aws configure' to set up AWS credentials"; fi
    if is_selected claude; then echo "  - Run 'claude' to authenticate and start using Claude CLI"; fi
    if is_selected docker; then echo "  - Log out and log in again to use docker without sudo"; fi
    if is_selected azure; then echo "  - Run 'az login' to authenticate with Azure"; fi
    if is_selected gcloud; then echo "  - Run 'gcloud auth login' to authenticate with Google Cloud"; fi
    if is_selected precommit; then echo "  - Run 'pre-commit install' in each repo that has a pre-commit config"; fi
    echo ""
}

main "$@"
