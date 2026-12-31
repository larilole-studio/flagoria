"""Loopback HTTP/1.1 WebSocket upgrade and delayed TCP relay for the join test."""

import asyncio
from itertools import count
from pathlib import Path
import random
import sys


HOST = "127.0.0.1"
HEADER_TIMEOUT = 5


async def upgrade_head(reader):
    head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), HEADER_TIMEOUT)
    start, *lines = head[:-4].split(b"\r\n")
    headers = dict(line.lower().split(b":", 1) for line in lines)
    connection = headers.get(b"connection", b"").split(b",")
    if (b"upgrade" not in [value.strip() for value in connection]
            or headers.get(b"upgrade", b"").strip() != b"websocket"):
        raise ValueError("missing WebSocket upgrade headers")
    return start, head


async def relay(reader, writer, seed):
    jitter = random.Random(seed)
    while data := await reader.read(16384):
        await asyncio.sleep(jitter.uniform(0.020, 0.050))
        writer.write(data)
        await writer.drain()
    writer.write_eof()
    await writer.drain()


async def proxy(client_in, client_out, server_port, connection):
    server_out = None
    try:
        start, request = await upgrade_head(client_in)
        if not (start.startswith(b"GET ") and start.endswith(b" HTTP/1.1")):
            raise ValueError("expected an HTTP/1.1 GET")
        server_in, server_out = await asyncio.wait_for(
            asyncio.open_connection(HOST, server_port), HEADER_TIMEOUT
        )
        await asyncio.sleep(0.080)
        server_out.write(request)
        await server_out.drain()
        start, response = await upgrade_head(server_in)
        if start.split()[:2] != [b"HTTP/1.1", b"101"]:
            raise ValueError("expected HTTP/1.1 101 Switching Protocols")
        # Hold the response while any early upstream frames remain buffered.
        await asyncio.sleep(0.080)
        client_out.write(response)
        await client_out.drain()
        print(f"WebSocket proxy: connection {connection} upgraded", flush=True)

        flows = (
            asyncio.create_task(relay(client_in, server_out, 2 * connection)),
            asyncio.create_task(relay(server_in, client_out, 2 * connection + 1)),
        )
        try:
            await asyncio.gather(*flows)
        finally:
            for flow in flows:
                flow.cancel()
            await asyncio.gather(*flows, return_exceptions=True)
    except (OSError, EOFError, ValueError, asyncio.LimitOverrunError, asyncio.TimeoutError) as error:
        print(
            f"WebSocket proxy: connection {connection}: {type(error).__name__}: {error}",
            file=sys.stderr,
            flush=True,
        )
    finally:
        client_out.close()
        if server_out is not None:
            server_out.close()


async def main(server_port, ready_path):
    connections = count(1)
    listener = await asyncio.start_server(
        lambda reader, writer: proxy(reader, writer, server_port, next(connections)),
        HOST,
        0,
    )
    async with listener:
        pending = ready_path.with_suffix(".tmp")
        pending.write_text(str(listener.sockets[0].getsockname()[1]))
        pending.replace(ready_path)
        # Permit cleanup even when the Godot runner is interrupted.
        await asyncio.wait_for(listener.serve_forever(), 90)


if __name__ == "__main__":
    asyncio.run(main(int(sys.argv[1]), Path(sys.argv[2])))
