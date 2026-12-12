// SPDX-License-Identifier: Apache-2.0
// Cloudflare Worker behind https://pygmalion.sh/install.
//
//   curl -fsSL https://pygmalion.sh/install | sh
//
// GET /install answers with the installer of the public repository (fetched
// from raw.githubusercontent.com), as text/plain so that a browser shows the
// script instead of downloading it. Any other route is a 404. No state, no
// secret, no binding. Not deployed by this repository: see ../PUBLISHING.md.
export const INSTALL_SOURCE =
  "https://raw.githubusercontent.com/agentik-studio/pygmalion-plugin/main/install.sh"

const TEXT = "text/plain; charset=utf-8"

export default {
  /**
   * @param {Request} request
   * @param {unknown} [_env]
   * @param {unknown} [_ctx]
   * @param {typeof fetch} [fetchImpl] replaced in tests
   */
  async fetch(request, _env, _ctx, fetchImpl = fetch) {
    const { pathname } = new URL(request.url)
    if (pathname !== "/install" || (request.method !== "GET" && request.method !== "HEAD")) {
      return new Response("not found. The installer is at /install\n", {
        status: 404,
        headers: { "content-type": TEXT },
      })
    }
    let upstream
    try {
      upstream = await fetchImpl(INSTALL_SOURCE, { headers: { accept: TEXT } })
    } catch {
      return new Response("the installer could not be fetched, try again\n", {
        status: 502,
        headers: { "content-type": TEXT, "cache-control": "no-store" },
      })
    }
    if (!upstream.ok) {
      return new Response("the installer is not available, try again\n", {
        status: 502,
        headers: { "content-type": TEXT, "cache-control": "no-store" },
      })
    }
    return new Response(request.method === "HEAD" ? null : upstream.body, {
      status: 200,
      headers: { "content-type": TEXT, "cache-control": "public, max-age=300" },
    })
  },
}
