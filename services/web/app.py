from flask import Flask, jsonify
import redis, os, json

app = Flask(__name__)

def get_redis_client():
    return redis.Redis(
        host=os.getenv("REDIS_HOST", "localhost"),
        port=int(os.getenv("REDIS_PORT", 6379)),
        db=0,
        socket_connect_timeout=5,
        socket_keepalive=True,
        health_check_interval=30
    )

r = get_redis_client()

@app.route('/')
def get_scores():
    try:
        data = r.get("scores")
        if data:
            return jsonify(json.loads(data))
        else:
            return jsonify({"msg": "No live matches"}), 204
    except json.JSONDecodeError:
        return jsonify({"error": "Invalid data in cache"}), 500
    except redis.ConnectionError:
        return jsonify({"error": "Cache unavailable"}), 503
    except Exception as e:
        return jsonify({"error": str(e)}), 500

if __name__ == "__main__":
    port = int(os.getenv("PORT", 5000))
    app.run(host='0.0.0.0', port=port)