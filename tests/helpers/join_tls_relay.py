"""Terminate the loopback Join fixture's TLS and relay to the WebSocket server."""

import asyncio
from pathlib import Path
import ssl
import sys


async def copy(source, sink):
    while chunk := await source.read(65536):
        sink.write(chunk)
        await sink.drain()


async def relay(client, client_writer):
    try:
        server, server_writer = await asyncio.open_connection("127.0.0.1", 9800)
        tasks = [asyncio.create_task(copy(client, server_writer)),
                 asyncio.create_task(copy(server, client_writer))]
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        server_writer.close()
    except OSError:
        pass
    finally:
        client_writer.close()


async def main(cert, key, ready):
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, key)
    async with await asyncio.start_server(relay, "127.0.0.1", 443, ssl=context) as server:
        Path(ready).touch()
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main(*sys.argv[1:]))
