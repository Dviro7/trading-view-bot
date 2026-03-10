#!/bin/bash
# Deploy trading-view-bot to remote server
# Usage: bash deploy.sh
# Requires: SSH access to the server (will prompt for password if no key)

SERVER="65.21.134.244"
USER="root"
REMOTE_DIR="/opt/trading-view-bot"

echo "========================================="
echo "  Deploying Trading Bot to $SERVER"
echo "========================================="

# Test SSH connection first
echo "[1/4] Testing SSH connection..."
ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "$USER@$SERVER" "echo 'SSH connection OK'" || {
  echo "ERROR: Cannot connect to $SERVER. Check your network and credentials."
  exit 1
}

# Create remote directory and copy files
echo "[2/4] Copying files to server..."
ssh -o StrictHostKeyChecking=no "$USER@$SERVER" "mkdir -p $REMOTE_DIR"
scp -o StrictHostKeyChecking=no \
    app.py requirements.txt \
    "$USER@$SERVER:$REMOTE_DIR/"

# Install dependencies and set up systemd service
echo "[3/4] Installing dependencies and configuring service..."
ssh -o StrictHostKeyChecking=no "$USER@$SERVER" bash << 'REMOTE'
set -e
cd /opt/trading-view-bot

# Install Python & pip if missing
apt-get update -qq && apt-get install -y -qq python3 python3-pip > /dev/null 2>&1

# Install Python dependencies
pip3 install -r requirements.txt -q

# Write systemd service
cat > /etc/systemd/system/trading-bot.service << 'SERVICE'
[Unit]
Description=TradingView Webhook Bot
After=network.target

[Service]
WorkingDirectory=/opt/trading-view-bot
ExecStart=/usr/local/bin/gunicorn -w 1 -b 0.0.0.0:5000 app:app
Restart=always
RestartSec=5
Environment=PYTHONUNBUFFERED=1

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
systemctl enable trading-bot
systemctl restart trading-bot
REMOTE

# Verify deployment
echo "[4/4] Verifying deployment..."
ssh -o StrictHostKeyChecking=no "$USER@$SERVER" "systemctl status trading-bot --no-pager"

echo ""
echo "========================================="
echo "  Deployment complete!"
echo "  Bot running at: http://$SERVER:5000"
echo "  Webhook URL:    http://$SERVER:5000/webhook"
echo "========================================="
echo ""
echo "To test: curl http://$SERVER:5000"
echo "To check logs: ssh $USER@$SERVER journalctl -u trading-bot -f"
