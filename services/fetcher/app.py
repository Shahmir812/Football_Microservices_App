import os, time, json, requests, redis
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

API_KEY = os.getenv("API_KEY", "")
REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))

if not API_KEY:
    logger.warning("API_KEY environment variable not set. Set it before running.")

def get_redis_client():
    """Create Redis client with connection pooling"""
    return redis.Redis(
        host=REDIS_HOST,
        port=REDIS_PORT,
        db=0,
        socket_connect_timeout=5,
        socket_keepalive=True,
        health_check_interval=30
    )

def fetch_data(r):
    """Fetch live football data from API and store in Redis"""
    url = "https://v3.football.api-sports.io/fixtures?live=all"
    headers = {'x-apisports-key': API_KEY}
    try:
        res = requests.get(url, headers=headers, timeout=10)
        res.raise_for_status()
        data = res.json().get('response', [])
        r.set("scores", json.dumps(data))
        logger.info(f"Scores updated in Redis. Fetched {len(data)} matches.")
        return True
    except requests.exceptions.RequestException as e:
        logger.error(f"API request error: {e}")
        return False
    except Exception as e:
        logger.error(f"Error fetching data: {e}")
        return False

def main():
    """Main loop with exponential backoff retry logic"""
    r = None
    retry_count = 0
    max_retries = 5
    base_wait = 5  # seconds
    
    while True:
        try:
            # Connect to Redis if not already connected
            if r is None:
                r = get_redis_client()
                r.ping()  # Test connection
                logger.info("Connected to Redis")
                retry_count = 0
            
            # Fetch and store data
            if fetch_data(r):
                time.sleep(60)  # Wait 60 seconds before next fetch
            else:
                # Retry on API error with backoff
                wait_time = base_wait * (2 ** retry_count)
                logger.info(f"Retrying in {wait_time}s (attempt {retry_count + 1}/{max_retries})")
                time.sleep(wait_time)
                retry_count = min(retry_count + 1, max_retries)
        
        except redis.ConnectionError:
            logger.error("Redis connection lost. Reconnecting...")
            r = None
            time.sleep(5)
        except Exception as e:
            logger.error(f"Unexpected error: {e}")
            r = None
            time.sleep(5)

if __name__ == "__main__":
    main()