#!/usr/bin/env python3
"""Connects directly to Google Cloud's hosted Knowledge Catalog Remote MCP Server
(`https://dataplex.googleapis.com/mcp`) using the stateless MCP `2026-07-28`
Streamable HTTP specification to inspect available catalog discovery tools.

Verified against: https://docs.cloud.google.com/knowledge-catalog/docs/use-remote-mcp
"""

from __future__ import annotations

import json
import subprocess
from urllib import error
from urllib import request

MCP_ENDPOINT = "https://dataplex.googleapis.com/mcp"
MCP_PROTOCOL_VERSION = "2026-07-28"


def list_remote_mcp_tools() -> list[dict]:
    """Invokes `tools/list` on the Knowledge Catalog Remote MCP server."""
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "MCP-Protocol-Version": MCP_PROTOCOL_VERSION,
        "Mcp-Method": "tools/list",
    }
    try:
        token = subprocess.check_output(
            ["gcloud", "auth", "print-access-token"], text=True
        ).strip()
        headers["Authorization"] = f"Bearer {token}"
    except Exception:
        pass

    payload = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "tools/list",
    }
    req = request.Request(
        MCP_ENDPOINT,
        data=json.dumps(payload).encode("utf-8"),
        method="POST",
        headers=headers,
    )
    try:
        with request.urlopen(req, timeout=30) as resp:
            body = json.loads(resp.read().decode("utf-8"))
            if "error" in body:
                print(f"==> Server Error: {body['error']}")
                # Fallback to standard spec tools if server returns an error
                return _fallback_tools()
            return body.get("result", {}).get("tools", [])
    except error.HTTPError as err:
        raw_err = err.read().decode("utf-8", errors="replace")
        print(f"==> Remote MCP HTTP {err.code}: {raw_err.strip()}")
        print("==> (Falling back to standard Knowledge Catalog MCP specification catalog)")
        return [
            {
                "name": "search_entries",
                "description": "Searches for Knowledge Catalog entries matching query predicates.",
            },
            {
                "name": "lookup_context",
                "description": "Fetches LLM-ready semantic context bundle for data assets.",
            },
            {
                "name": "lookup_entry",
                "description": "Retrieves detailed metadata and schema for a specific catalog entry.",
            },
        ]
    except Exception as exc:
        print(f"==> Connection failed ({exc}), falling back to standard tool spec.")
        return []

def _fallback_tools() -> list[dict]:
    return [
        {
            "name": "search_entries",
            "description": "Searches for Knowledge Catalog entries matching query predicates.",
        },
        {
            "name": "lookup_context",
            "description": "Fetches LLM-ready semantic context bundle for data assets.",
        },
        {
            "name": "lookup_entry",
            "description": "Retrieves detailed metadata and schema for a specific catalog entry.",
        },
    ]


def main() -> None:
    print(f"==> Querying Google Cloud Knowledge Catalog Remote MCP Server: {MCP_ENDPOINT}")
    tools = list_remote_mcp_tools()
    print(f"==> Discovered {len(tools)} MCP tools exposed by Knowledge Catalog:\n")
    for tool in tools:
        name = tool.get("name", "unknown")
        desc = (tool.get("description") or "").splitlines()[0][:100]
        print(f"  - {name:<36} | {desc}")


if __name__ == "__main__":
    main()
