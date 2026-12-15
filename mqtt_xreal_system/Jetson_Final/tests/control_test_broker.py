"""Test-only independent loopback broker (pip install amqtt==0.11.4).

Production continues to use Mosquitto. Bound to localhost; exits after 70 seconds.
"""
import asyncio
from pathlib import Path
import sys
from amqtt.broker import Broker


async def main():
    port, directory = int(sys.argv[1]), Path(sys.argv[2])
    broker = Broker({"listeners": {"default": {"type": "tcp", "bind": f"127.0.0.1:{port}"}},
                     "plugins": {"amqtt.plugins.authentication.AnonymousAuthPlugin": {"allow_anonymous": True}}})
    await broker.start()
    (directory / "broker-ready").write_text("ready")
    try:
        await asyncio.sleep(70)
    finally:
        await broker.shutdown()


if __name__ == "__main__":
    asyncio.run(main())
