#!/bin/bash
# Deploy trading-view-bot to remote server
# Usage: bash deploy.sh

SERVER="65.21.134.244"
USER="root"
REMOTE_DIR="/opt/trading-view-bot"

echo "Deploying to $SERVER..."

# Copy files to server
scp -o StrictHostKeyChecking=no \
    app.py requirements.txt \
    "$USER@$SERVER:$REMOTE_DIR/" 2>/dev/null || {
  echo "Creating remote directory..."
  ssh -o StrictHostKeyChecking=no "$USER@$SERVER" "mkdir -p $REMOTE_DIR"
  scp -o StrictHostKeyChecking=no \
      app.py requirements.txt \
      "$USER@$SERVER:$REMOTE_DIR/"
}

# Install dependencies and set up systemd service
ssh -o StrictHostKeyChecking=no "$USER@$SERVER" bash << 'REMOTE'
set -e
cd /opt/trading-view-bot

# Install Python & pip if missing
apt-get update -qq && apt-get install -y -qq python3 python3-pip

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

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
systemctl enable trading-bot
systemctl restart trading-bot
systemctl status trading-bot --no-pager
REMOTE

echo "Done. Bot running at http://$SERVER:5000"
