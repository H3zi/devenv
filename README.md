# VM Setup Script

Automated setup script for new Ubuntu/Debian VMs with selective installation.

## Usage

```bash
./install.sh [options...]
```

**Remote:**
```bash
curl -fsSL https://raw.githubusercontent.com/H3zi/devenv/main/install.sh | bash -s -- [options...]
```

## Options

| Option      | Description                                                        |
|-------------|--------------------------------------------------------------------|
| `all`       | Install everything                                                 |
| `zsh`       | zsh + oh-my-zsh + plugins                                          |
| `github`    | GitHub CLI                                                         |
| `awscli`    | AWS CLI v2 (x86_64/arm64)                                          |
| `uv`        | uv (Python package manager)                                        |
| `claude`    | Claude CLI                                                         |
| `utils`     | build-essential, git-lfs, htop, jq, psql, tmux                     |
| `docker`    | Docker Engine + Compose plugin                                     |
| `k8s`       | kubectl + Helm 3                                                   |
| `terraform` | Terraform                                                          |
| `azure`     | Azure CLI                                                          |
| `gcloud`    | Google Cloud CLI                                                   |
| `node`      | nvm + Node 24 + pnpm 10                                            |
| `precommit` | pre-commit (installs uv if missing)                                |
| `conda`     | Miniconda                                                          |
| `ai`        | codex, pi, fal, prime, mcp-proxy-for-aws-cli (installs uv + node if missing) |
| `nvme`      | Mount NVMe instance store at `/mnt`                                |

You can run the script again on the same machine. It skips or updates the components that are already installed.

`nvme` formats a disk only if the disk is blank. It mounts an existing ext4 disk without formatting it, and it skips a disk that has partitions or any other content.

## Examples

```bash
# Install everything
curl -fsSL https://raw.githubusercontent.com/H3zi/devenv/main/install.sh | bash -s -- all

# Install only zsh and claude
curl -fsSL https://raw.githubusercontent.com/H3zi/devenv/main/install.sh | bash -s -- zsh claude

# Install dev tools
curl -fsSL https://raw.githubusercontent.com/H3zi/devenv/main/install.sh | bash -s -- zsh github awscli uv claude

# Install infrastructure tools
curl -fsSL https://raw.githubusercontent.com/H3zi/devenv/main/install.sh | bash -s -- docker k8s terraform
```

## Requirements

- Ubuntu/Debian-based system
- sudo privileges
- Internet connection
