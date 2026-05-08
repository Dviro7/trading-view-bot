import os
from functools import wraps
from flask import Flask, request, jsonify

app = Flask(__name__)

# שמירת מצב הפוזיציה
trade_state = {
    "position": None,  # None / long / short
    "size": 0,
    "enabled": True,
}

REMOTE_CONTROL_TOKEN = os.environ.get("REMOTE_CONTROL_TOKEN")


def require_token(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if not REMOTE_CONTROL_TOKEN:
            return jsonify({"error": "Remote control disabled: REMOTE_CONTROL_TOKEN not set"}), 503
        auth = request.headers.get("Authorization", "")
        token = auth[7:] if auth.startswith("Bearer ") else request.headers.get("X-Auth-Token", "")
        if token != REMOTE_CONTROL_TOKEN:
            return jsonify({"error": "Unauthorized"}), 401
        return view(*args, **kwargs)
    return wrapper


@app.route('/')
def home():
    return "Simulated Trading Bot is Live!"

@app.route('/webhook', methods=['POST'])
def webhook():
    data = request.get_json()

    if not data or 'stochastic' not in data:
        return jsonify({"error": "Missing 'stochastic' field"}), 400

    if not trade_state["enabled"]:
        return jsonify({"action": "Bot is paused, no action taken"}), 200

    stochastic = float(data['stochastic'])
    response = {}

    # כניסה ללונג
    if stochastic <= -90 and trade_state["position"] is None:
        trade_state["position"] = "long"
        trade_state["size"] = 1.0
        response["action"] = "Opened LONG x20 at stochastic -90"

    # כניסה לשורט
    elif stochastic >= 90 and trade_state["position"] is None:
        trade_state["position"] = "short"
        trade_state["size"] = 1.0
        response["action"] = "Opened SHORT x20 at stochastic +90"

    # סגירת חצי פוזיציה ב־0.01
    elif abs(stochastic) <= 0.01 and trade_state["position"] and trade_state["size"] == 1.0:
        trade_state["size"] = 0.5
        response["action"] = "Closed HALF of position at stochastic 0.01"

    # סגירת לונג אם stochastic > 89
    elif trade_state["position"] == "long" and stochastic >= 89:
        response["action"] = "Closed FULL LONG position at stochastic >= 89"
        trade_state["position"] = None
        trade_state["size"] = 0

    # סגירת שורט אם stochastic < -89
    elif trade_state["position"] == "short" and stochastic <= -89:
        response["action"] = "Closed FULL SHORT position at stochastic <= -89"
        trade_state["position"] = None
        trade_state["size"] = 0

    # סגירה בשינוי כיוון
    elif (trade_state["position"] == "long" and stochastic > 0) or \
         (trade_state["position"] == "short" and stochastic < 0):
        response["action"] = f"Closed FULL {trade_state['position']} position due to direction change"
        trade_state["position"] = None
        trade_state["size"] = 0

    else:
        response["action"] = "No trade action taken"

    print(f"[{trade_state['position']}] Stochastic: {stochastic} -> {response['action']}")
    return jsonify(response)


@app.route('/control/status', methods=['GET'])
@require_token
def control_status():
    return jsonify(trade_state)


@app.route('/control/pause', methods=['POST'])
@require_token
def control_pause():
    trade_state["enabled"] = False
    return jsonify({"action": "Bot paused", "state": trade_state})


@app.route('/control/resume', methods=['POST'])
@require_token
def control_resume():
    trade_state["enabled"] = True
    return jsonify({"action": "Bot resumed", "state": trade_state})


@app.route('/control/close', methods=['POST'])
@require_token
def control_close():
    if trade_state["position"] is None:
        return jsonify({"action": "No open position to close", "state": trade_state})
    closed = trade_state["position"]
    trade_state["position"] = None
    trade_state["size"] = 0
    return jsonify({"action": f"Manually closed {closed} position", "state": trade_state})


@app.route('/control/reset', methods=['POST'])
@require_token
def control_reset():
    trade_state["position"] = None
    trade_state["size"] = 0
    trade_state["enabled"] = True
    return jsonify({"action": "State reset", "state": trade_state})


if __name__ == '__main__':
    app.run(debug=True)
