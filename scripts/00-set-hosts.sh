#!/usr/bin/env bash

# 1. Automatically detect the Docker host IP
MY_HOST_IP=$(ip addr show docker0 | grep -Po 'inet \K[\d.]+')

if [ -z "$MY_HOST_IP" ]; then
    echo "Error: Could not detect docker0 bridge IP address."
    exit 1
fi

HOSTS_FILE="/etc/hosts"

# 2. DEFINE YOUR TARGETS HERE
# Add as many hostnames as you want inside the parentheses, separated by spaces
TARGETS=("sonarr" "radarr" "prowlarr" "plex" "qbittorrent")

# 3. Check for root privileges
if [ "$EUID" -ne 0 ]; then
  echo "Please run this script with sudo:"
  echo "sudo $0"
  exit 1
fi

# 4. Loop through each target and add/update it
for TARGET_HOSTNAME in "${TARGETS[@]}"; do
    if grep -Fq "$TARGET_HOSTNAME" "$HOSTS_FILE"; then
        # Entry exists: Update the IP address inline using sed
        sed -i "s/.*[[:space:]]$TARGET_HOSTNAME\$/$MY_HOST_IP $TARGET_HOSTNAME/" "$HOSTS_FILE"
        echo "Updated: $MY_HOST_IP -> $TARGET_HOSTNAME"
    else
        # Entry does not exist: Append it to the file
        echo -e "$MY_HOST_IP\t$TARGET_HOSTNAME" >> "$HOSTS_FILE"
        echo "Added:   $MY_HOST_IP -> $TARGET_HOSTNAME"
    fi
done

