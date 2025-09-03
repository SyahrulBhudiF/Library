#!/bin/bash

# Zen Browser Auto Updater Script
# Created for updating Zen Browser AppImage automatically

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
ZEN_APPIMAGE_PATH="$HOME/.local/share/AppImage/ZenBrowser.AppImage"
ZEN_BACKUP_DIR="$HOME/.local/share/AppImage"
GITHUB_API_URL="https://api.github.com/repos/zen-browser/desktop/releases/latest"
TEMP_DIR="/tmp"

# Functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

get_current_version() {
    if [[ -f "$ZEN_APPIMAGE_PATH" ]]; then
        "$ZEN_APPIMAGE_PATH" --version 2>/dev/null | grep -oP "Mozilla Zen \K[0-9]+\.[0-9]+\.[0-9]+[a-z]*" || echo "unknown"
    else
        echo "not_installed"
    fi
}

get_latest_version() {
    curl -s "$GITHUB_API_URL" | grep '"tag_name"' | cut -d'"' -f4 2>/dev/null || echo "unknown"
}

get_download_url() {
    local arch=$(uname -m)
    if [[ "$arch" == "x86_64" ]]; then
        curl -s "$GITHUB_API_URL" | grep '"browser_download_url".*zen-x86_64\.AppImage"' | head -1 | cut -d'"' -f4
    elif [[ "$arch" == "aarch64" ]]; then
        curl -s "$GITHUB_API_URL" | grep '"browser_download_url".*zen-aarch64\.AppImage"' | head -1 | cut -d'"' -f4
    else
        log_error "Unsupported architecture: $arch"
        exit 1
    fi
}

check_dependencies() {
    local deps=("curl" "wget" "grep" "cut")
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            log_error "Required dependency '$dep' not found. Please install it first."
            exit 1
        fi
    done
}

backup_current() {
    if [[ -f "$ZEN_APPIMAGE_PATH" ]]; then
        local backup_name="ZenBrowser.AppImage.backup-$(date +%Y%m%d-%H%M%S)"
        log_info "Creating backup: $backup_name"
        cp "$ZEN_APPIMAGE_PATH" "$ZEN_BACKUP_DIR/$backup_name"
        log_success "Backup created successfully"
    fi
}

download_latest() {
    local download_url="$1"
    local temp_file="$TEMP_DIR/zen-browser-latest-$(date +%s).AppImage"
    
    log_info "Downloading latest version..."
    if wget -q --show-progress -O "$temp_file" "$download_url"; then
        echo "$temp_file"
        return 0
    else
        log_error "Failed to download latest version"
        return 1
    fi
}

install_update() {
    local temp_file="$1"
    
    log_info "Installing update..."
    
    # Create directory if it doesn't exist
    mkdir -p "$(dirname "$ZEN_APPIMAGE_PATH")"
    
    # Move new AppImage
    mv "$temp_file" "$ZEN_APPIMAGE_PATH"
    
    # Make executable
    chmod +x "$ZEN_APPIMAGE_PATH"
    
    log_success "Update installed successfully"
}

cleanup_old_backups() {
    log_info "Cleaning up old backups (keeping last 3)..."
    cd "$ZEN_BACKUP_DIR"
    ls -t ZenBrowser.AppImage.backup-* 2>/dev/null | tail -n +4 | xargs -r rm -f
    log_success "Old backups cleaned up"
}

show_help() {
    echo "Zen Browser Auto Updater"
    echo ""
    echo "Usage: $(basename "$0") [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -h, --help        Show this help message"
    echo "  -c, --check       Only check for updates (don't install)"
    echo "  -f, --force       Force update even if versions match"
    echo "  -q, --quiet       Quiet mode (minimal output)"
    echo "  --no-backup       Skip creating backup"
    echo "  --no-cleanup      Skip cleaning old backups"
    echo ""
    echo "Examples:"
    echo "  $(basename "$0")                 # Check and update if needed"
    echo "  $(basename "$0") --check         # Only check for updates"
    echo "  $(basename "$0") --force         # Force update"
    echo ""
}

main() {
    local check_only=false
    local force_update=false
    local quiet_mode=false
    local create_backup=true
    local cleanup_backups=true
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -c|--check)
                check_only=true
                shift
                ;;
            -f|--force)
                force_update=true
                shift
                ;;
            -q|--quiet)
                quiet_mode=true
                shift
                ;;
            --no-backup)
                create_backup=false
                shift
                ;;
            --no-cleanup)
                cleanup_backups=false
                shift
                ;;
            *)
                log_error "Unknown option: $1"
                show_help
                exit 1
                ;;
        esac
    done
    
    # Quiet mode setup
    if [[ "$quiet_mode" == true ]]; then
        exec 1>/dev/null
    fi
    
    log_info "Starting Zen Browser update check..."
    
    # Check dependencies
    check_dependencies
    
    # Get current and latest versions
    local current_version=$(get_current_version)
    local latest_version=$(get_latest_version)
    
    log_info "Current version: $current_version"
    log_info "Latest version: $latest_version"
    
    if [[ "$latest_version" == "unknown" ]]; then
        log_error "Failed to fetch latest version information"
        exit 1
    fi
    
    if [[ "$current_version" == "not_installed" ]]; then
        log_warning "Zen Browser not found, installing latest version..."
        force_update=true
    elif [[ "$current_version" == "$latest_version" && "$force_update" == false ]]; then
        log_success "Zen Browser is already up to date!"
        exit 0
    fi
    
    if [[ "$check_only" == true ]]; then
        if [[ "$current_version" != "$latest_version" ]]; then
            log_warning "Update available: $current_version → $latest_version"
            exit 1
        else
            log_success "No updates available"
            exit 0
        fi
    fi
    
    # Get download URL
    local download_url=$(get_download_url)
    if [[ -z "$download_url" ]]; then
        log_error "Failed to get download URL"
        exit 1
    fi
    
    log_info "Update available: $current_version → $latest_version"
    
    # Create backup if requested and current version exists
    if [[ "$create_backup" == true && "$current_version" != "not_installed" ]]; then
        backup_current
    fi
    
    # Download latest version
    local temp_file
    if temp_file=$(download_latest "$download_url"); then
        # Install update
        install_update "$temp_file"
        
        # Verify installation
        local new_version=$(get_current_version)
        if [[ "$new_version" == "$latest_version" ]]; then
            log_success "Successfully updated to version $new_version"
        else
            log_error "Update verification failed. Expected: $latest_version, Got: $new_version"
            exit 1
        fi
        
        # Cleanup old backups
        if [[ "$cleanup_backups" == true ]]; then
            cleanup_old_backups
        fi
        
        log_success "Zen Browser update completed successfully!"
    else
        log_error "Failed to download update"
        exit 1
    fi
}

# Run main function with all arguments
main "$@"
