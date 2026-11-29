## Current library docs (Context7)

Use the Context7 MCP tools to fetch current documentation whenever the user asks about a library, framework, SDK, API, CLI tool, or cloud service — even well-known ones like React, Next.js, Prisma, Express, Tailwind, Django, or Spring Boot. This includes API syntax, configuration, version migration, library-specific debugging, setup instructions, and CLI tool usage. Use it even when you think you know the answer: your training data may not reflect recent changes. Prefer it over web search for library docs.

Do not use it for: refactoring, writing scripts from scratch, debugging business logic, code review, or general programming concepts.

Steps:
1. Call `resolve-library-id` with the library name and what to look up, unless the user gave an exact `/org/project` ID.
2. Pick the best match by exact name, description relevance, snippet count, source reputation (High/Medium preferred) and benchmark score. If nothing fits, retry with another name ("next.js" not "nextjs") or a rephrased query. Use a version-specific ID when the user names a version.
3. Call `query-docs` with that ID and a question scoped to one concept. For several distinct concepts, make one call per concept.
4. Answer from the fetched docs.

If no Context7 tools are available in this session, say so once in a short line (the kit plugin provides the server, so `/mcp` shows whether it failed to connect), then carry on with other sources. Context7 works without an account at a low rate limit; on HTTP 429, tell the user that a free key from context7.com raises it.
