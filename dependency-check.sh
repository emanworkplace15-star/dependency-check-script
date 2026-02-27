#!/usr/bin/env bash                                                                                                                                                                         
                                                                                                                                                                                              
  # dependency-check.sh                                                                                                                                                                       
  # Checks and installs: Docker, Git, Curl, JQ on Ubuntu/Debian systems                                                                                                                       
                  
  # ─── Colors ───────────────────────────────────────────────────────────────────
  GREEN='\033[0;32m'
  YELLOW='\033[1;33m'
  RED='\033[0;31m'
  BLUE='\033[0;34m'
  NC='\033[0m' # No Color

  # ─── Tools to check ───────────────────────────────────────────────────────────
  # Format: "display_name:command:install_package"
  TOOLS=(
      "Docker:docker:docker.io"
      "Git:git:git"
      "Curl:curl:curl"
      "JQ:jq:jq"
  )

  # ─── Tracking arrays ──────────────────────────────────────────────────────────
  declare -A TOOL_STATUS   # Stores final status: OK, INSTALLED, FAILED

  # ─── Helper functions ─────────────────────────────────────────────────────────
  log_info()    { echo -e "${BLUE}[INFO]${NC}    $1"; }
  log_ok()      { echo -e "${GREEN}[OK]${NC}      $1"; }
  log_warn()    { echo -e "${YELLOW}[WARNING]${NC} $1"; }
  log_error()   { echo -e "${RED}[ERROR]${NC}   $1"; }
  log_divider() { echo "──────────────────────────────────────────────"; }

  install_tool() {
      local display_name="$1"
      local package="$2"

      log_info "Installing $display_name..."

      if ! sudo apt-get update -qq 2>/dev/null; then
          log_error "apt-get update failed. Cannot install $display_name."
          return 1
      fi

      if sudo apt-get install -y "$package" -qq 2>/dev/null; then
          log_ok "$display_name installed successfully."
          return 0
      else
          log_error "Failed to install $display_name."
          return 1
      fi
  }

  # ─── Main check loop ──────────────────────────────────────────────────────────
  echo ""
  echo -e "${BLUE}========================================${NC}"
  echo -e "${BLUE}      DEPENDENCY CHECK STARTING         ${NC}"
  echo -e "${BLUE}========================================${NC}"
  echo ""

  for entry in "${TOOLS[@]}"; do
      IFS=':' read -r display_name cmd package <<< "$entry"

      log_divider
      log_info "Checking: $display_name"

      if command -v "$cmd" &>/dev/null; then
          version=$(${cmd} --version 2>/dev/null | head -n1)
          log_ok "$display_name is already installed. ($version)"
          TOOL_STATUS["$display_name"]="OK"

          # If Docker already installed, check if user is in docker group
          if [[ "$display_name" == "Docker" ]]; then
              if ! groups "$USER" | grep -q "\bdocker\b"; then
                  log_warn "$USER is not in docker group. Adding..."
                  if sudo usermod -aG docker "$USER"; then
                      log_ok "$USER added to docker group. (Re-login required to take effect)"
                  else
                      log_warn "Failed to add $USER to docker group."
                  fi
              else
                  log_ok "$USER is already in docker group."
              fi
          fi
      else
          log_warn "$display_name is not installed."

          if install_tool "$display_name" "$package"; then
              TOOL_STATUS["$display_name"]="INSTALLED"

              # If Docker was installed, add current user to docker group and start service
              if [[ "$display_name" == "Docker" ]]; then
                  log_info "Adding $USER to docker group..."
                  if sudo usermod -aG docker "$USER"; then
                      log_ok "$USER added to docker group. (Re-login required to take effect)"
                  else
                      log_warn "Failed to add $USER to docker group."
                  fi

                  log_info "Starting Docker service..."
                  sudo systemctl stop docker.socket 2>/dev/null
                  sudo systemctl reset-failed docker 2>/dev/null
                  if sudo systemctl enable docker --quiet && sudo systemctl restart docker; then
                      log_ok "Docker service started successfully."
                  else
                      log_error "Docker service failed to start."
                  fi
              fi
          else
              TOOL_STATUS["$display_name"]="FAILED"
          fi
      fi

      echo ""
  done

  # ─── Final summary report ─────────────────────────────────────────────────────
  log_divider
  echo -e "${BLUE}             FINAL SUMMARY REPORT         ${NC}"
  log_divider

  all_ok=true
  for entry in "${TOOLS[@]}"; do
      IFS=':' read -r display_name cmd package <<< "$entry"
      status="${TOOL_STATUS[$display_name]}"

      case "$status" in
          OK)
              echo -e "  $display_name: ${GREEN}OK${NC}"
              ;;
          INSTALLED)
              echo -e "  $display_name: ${GREEN}INSTALLED${NC}"
              ;;
          FAILED)
              echo -e "  $display_name: ${RED}FAILED${NC}"
              all_ok=false
              ;;
      esac
  done

  log_divider

  if $all_ok; then
      echo -e "${GREEN}Overall Status: SUCCESS — All dependencies are available.${NC}"
      exit 0
  else
      echo -e "${YELLOW}Overall Status: PARTIAL — One or more installations failed.${NC}"
      exit 1
  fi

