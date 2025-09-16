#!/bin/bash

# Zen Browser Auto Updater - Clean & Simple
set -e

# Config
ZEN_PATH="$HOME/.local/share/AppImage/ZenBrowser.AppImage"
BACKUP_DIR="$HOME/.local/share/AppImage"
API_URL="https://api.github.com/repos/zen-browser/desktop/releases/latest"

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

# Simple logging
log() { echo -e "${BLUE}[INFO]${NC} $1" >&2; }
success() { echo -e "${GREEN}[OK]${NC} $1" >&2; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1" >&2; }
error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

# Check dependencies
check_deps() {
    for cmd in curl grep cut; do
        command -v "$cmd" >/dev/null || { error "Missing: $cmd"; exit 1; }
    done
    if ! command -v aria2c >/dev/null && ! command -v wget >/dev/null; then
        error "Need aria2c or wget. Install with: sudo dnf install aria2"
        exit 1
    fi
}

# Get versions
get_current_version() {
    if [[ -f "$ZEN_PATH" ]]; then
        "$ZEN_PATH" --version 2>/dev/null | grep -oP "Mozilla Zen \K[0-9]+\.[0-9]+\.[0-9]+[a-z]*" || echo "unknown"
    else
        echo "not_installed"
    fi
}

get_latest_version() {
    curl -s "$API_URL" | grep '"tag_name"' | cut -d'"' -f4 2>/dev/null || echo "unknown"
}

get_download_url() {
    local arch=$(uname -m)
    case "$arch" in
        x86_64) curl -s "$API_URL" | grep '"browser_download_url".*zen-x86_64\.AppImage"' | head -1 | cut -d'"' -f4 ;;
        aarch64) curl -s "$API_URL" | grep '"browser_download_url".*zen-aarch64\.AppImage"' | head -1 | cut -d'"' -f4 ;;
        *) error "Unsupported architecture: $arch"; exit 1 ;;
    esac
}

# Backup current version
backup() {
    [[ -f "$ZEN_PATH" ]] || return 0
    local backup_file="$BACKUP_DIR/ZenBrowser.AppImage.backup-$(date +%Y%m%d-%H%M%S)"
    log "Creating backup..."
    cp "$ZEN_PATH" "$backup_file"
    success "Backup created"
}

# Download new version
download() {
    local url="$1"
    local temp_file="/tmp/zen-browser-$(date +%s).AppImage"
    
    log "Downloading latest version..."
    
    # Try aria2c first (faster), fallback to wget
    if command -v aria2c >/dev/null; then
        log "Using aria2c (faster download)..."
        aria2c --split=4 --max-connection-per-server=4 --continue=true \
               --check-certificate=false --out="$(basename "$temp_file")" \
               --dir="$(dirname "$temp_file")" "$url" >&2
    else
        log "Using wget..."
        wget --progress=bar:force --tries=3 --continue \
             --no-check-certificate -O "$temp_file" "$url" >&2
    fi
    
    # Verify download
    if [[ -f "$temp_file" && -s "$temp_file" ]]; then
        local size_mb=$(($(stat -c%s "$temp_file" 2>/dev/null || echo 0) / 1024 / 1024))
        if [[ $size_mb -gt 50 ]]; then
            success "Downloaded ${size_mb}MB successfully"
            echo "$temp_file"
        else
            error "File too small: ${size_mb}MB"
            rm -f "$temp_file"
            return 1
        fi
    else
        error "Download failed"
        return 1
    fi
}

# Install update
install() {
    local temp_file="$1"
    log "Installing update..."
    mkdir -p "$(dirname "$ZEN_PATH")"
    mv "$temp_file" "$ZEN_PATH"
    chmod +x "$ZEN_PATH"
    success "Update installed"
}

# Cleanup old backups (keep last 3)
cleanup() {
    log "Cleaning up old backups..."
    cd "$BACKUP_DIR" && ls -t ZenBrowser.AppImage.backup-* 2>/dev/null | tail -n +4 | xargs -r rm -f
    success "Cleanup done"
}

# Show help
show_help() {
    echo "Zen Browser Auto Updater"
    echo ""
    echo "Usage: $(basename "$0") [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -h, --help     Show this help"
    echo "  -c, --check    Only check for updates"
    echo "  -f, --force    Force update"
    echo "  -q, --quiet    Quiet mode"
    echo "  --no-backup    Skip backup"
    echo "  --no-cleanup   Skip cleanup"
    echo ""
    echo "Examples:"
    echo "  $(basename "$0")           # Update if needed"
    echo "  $(basename "$0") --check   # Check only"
    echo "  $(basename "$0") --force   # Force update"
}

# Main function
main() {
    local check_only=false force=false quiet=false backup_enabled=true cleanup_enabled=true
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help) show_help; exit 0 ;;
            -c|--check) check_only=true ;;
            -f|--force) force=true ;;
            -q|--quiet) quiet=true ;;
            --no-backup) backup_enabled=false ;;
            --no-cleanup) cleanup_enabled=false ;;
            *) error "Unknown option: $1"; show_help; exit 1 ;;
        esac
        shift
    done
    
    # Quiet mode
    [[ "$quiet" == true ]] && exec 2>/dev/null
    
    log "Checking for Zen Browser updates..."
    
    # Check dependencies
    check_deps
    
    # Get versions
    local current=$(get_current_version)
    local latest=$(get_latest_version)
    
    log "Current: $current | Latest: $latest"
    
    [[ "$latest" == "unknown" ]] && { error "Failed to get latest version"; exit 1; }
    
    # Check if update needed
    if [[ "$current" == "not_installed" ]]; then
        log "Zen Browser not installed, installing..."
        force=true
    elif [[ "$current" == "$latest" && "$force" == false ]]; then
        success "Already up to date ($current)"
        exit 0
    fi
    
    # Check only mode
    if [[ "$check_only" == true ]]; then
        if [[ "$current" != "$latest" ]]; then
            warn "Update available: $current → $latest"
            exit 1
        else
            success "No updates available"
            exit 0
        fi
    fi
    
    # Get download URL
    local download_url=$(get_download_url)
    [[ -z "$download_url" ]] && { error "Failed to get download URL"; exit 1; }
    
    log "Update available: $current → $latest"
    
    # Backup, download, install
    [[ "$backup_enabled" == true && "$current" != "not_installed" ]] && backup
    
    local temp_file
    if temp_file=$(download "$download_url"); then
        install "$temp_file"
        
        # Verify installation
        local new_version=$(get_current_version)
        if [[ "$new_version" == "$latest" ]]; then
            success "Successfully updated to $new_version"
        else
            error "Update verification failed. Got: $new_version, Expected: $latest"
            exit 1
        fi
        
        [[ "$cleanup_enabled" == true ]] && cleanup
        success "Zen Browser update completed!"
    else
        error "Download failed"
        exit 1
    fi
}

# Run main with all arguments
main "$@"