#!/bin/bash

# --- Configuration ---
# The script will prompt you for your username and password.

# --- Advanced Configuration ---
# Base URL of the login server
BASE_URL="https://agnigarh.iitg.ac.in:1442"

# The URL to hit to keep the session alive.
# This is a common endpoint; it might be different if this doesn't work.
KEEPALIVE_URL="${BASE_URL}/keepalive"

# Session expires in 1400 seconds. We will refresh every 1200 seconds (20 minutes).
REFRESH_INTERVAL=1200

# File to store session cookies
COOKIE_JAR="/tmp/iitg_cookies.txt"

# Pretend to be a Firefox browser
USER_AGENT="Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:109.0) Gecko/20100101 Firefox/117.0"

# --- Functions ---

# Function to perform the initial login
do_login() {
    echo "$(date): Attempting to log in..."

    # Step 1: Fetch the login page to get the magic token
    MAGIC=$(curl -s -k -c "$COOKIE_JAR" -A "$USER_AGENT" "${BASE_URL}/login?" | grep 'name="magic"' | sed -E 's/.*value="([^"]+)".*/\1/')

    if [ -z "$MAGIC" ]; then
        echo "$(date): Error: Could not extract magic token. Cannot log in."
        return 1
    fi
    echo "$(date): Extracted magic token: $MAGIC"

    # Step 2: Send the POST request and capture the response body.
    # A successful login returns an HTML page with a JavaScript redirect to "keepalive".
    response_body=$(curl -s -k -L \
        -A "$USER_AGENT" \
        -b "$COOKIE_JAR" -c "$COOKIE_JAR" \
        -X POST \
        --referer "${BASE_URL}/login?" \
        --data-urlencode "username=${USERNAME}" \
        --data-urlencode "password=${PASSWORD}" \
        --data-urlencode "magic=${MAGIC}" \
        "${BASE_URL}/login")

    echo "$(date): Analyzing server response..."

    # Check if the response body contains the JavaScript redirect to the "keepalive" page.
    # This is a more reliable indicator of success for this server.
    case "$response_body" in
    *keepalive*)
        echo "$(date): Login successful! Server is redirecting to keepalive."
        return 0
        ;;
    *)
        echo "$(date): Login failed. Server response did not indicate success."
        # Clean up cookie file on failure
        rm -f "$COOKIE_JAR"
        return 1
        ;;
    esac
}

# Function to send a keepalive request
send_keepalive() {
    echo "$(date): Sending keepalive request to refresh session."

    # Hit the keepalive URL using the stored session cookies
    # We check the HTTP status code to ensure it was successful (200 OK)
    http_status=$(curl -s -k -w "%{http_code}" \
        -A "$USER_AGENT" \
        -b "$COOKIE_JAR" \
        -o /dev/null \
        "$KEEPALIVE_URL")

    if [ "$http_status" -ne 200 ]; then
        echo "$(date): Keepalive failed with status $http_status. Session may have expired. Re-logging in..."
        # Attempt to log in again
        do_login
    else
        echo "$(date): Keepalive successful (Status: $http_status)."
    fi
}

# --- Main Script Logic ---

# Ensure terminal echo is restored on exit, even if the script is interrupted
trap 'stty echo' EXIT

# --- Get Credentials ---
read -p "Enter your IITG username: " USERNAME

# Check if username is empty
if [ -z "${USERNAME}" ]; then
    echo "Username cannot be empty. Exiting."
    exit 1
fi

# Prompt for password without echoing it to the screen.
# This method is more portable than 'read -s'.
printf "Enter password for ${USERNAME}: "
stty -echo
read PASSWORD
stty echo
echo # Move to a new line after password input

# Check if password is empty
if [ -z "${PASSWORD}" ]; then
    echo "Password cannot be empty. Exiting."
    exit 1
fi

# Initial login
do_login

# If the cookie file exists, the login was likely successful. Start the loop.
if [ -f "$COOKIE_JAR" ]; then
    echo "$(date): Starting persistence loop. Refreshing every $REFRESH_INTERVAL seconds."
    while true; do
        sleep "$REFRESH_INTERVAL"
        send_keepalive
    done
else
    echo "$(date): Login failed. Exiting script."
    exit 1
fi
