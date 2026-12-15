# Hand-off: add sonicflow.nathanfennel.com to Vercel

Give the prompt below to an agent that is signed in to Nathan's Vercel account with permission to change projects. That can be the Vercel dashboard, a signed-in `vercel` CLI, or a Vercel connector with project write access.

---

Add the domain `sonicflow.nathanfennel.com` to my existing Vercel project and check that it works. I've already approved this. Don't change anything else.

**Where:**
- Vercel team "Nathan Fennel's projects" (`team_4XxwBQjEz3krxaqWiyyw7O0d`).
- Project `nathanfennel-com` (`prj_aKYpf7NxYItvXef9d1CAnkm3qnz9`). It deploys the `main` branch of GitHub `fennelouski/nathanfennel.com`.

**Do this:**
1. Add `sonicflow.nathanfennel.com` to that project as a production domain, with no redirect and no git branch. Use one of these:
   - Dashboard: Project, then Settings, then Domains, then Add.
   - CLI: `vercel domains add sonicflow.nathanfennel.com nathanfennel-com --scope <team>`.
   - API: `POST /v10/projects/prj_aKYpf7NxYItvXef9d1CAnkm3qnz9/domains?teamId=team_4XxwBQjEz3krxaqWiyyw7O0d` with body `{"name":"sonicflow.nathanfennel.com"}`.
2. `nathanfennel.com` already uses Vercel's nameservers, and other subdomains (superkidmaker, weather) already work the same way. So no DNS record should be needed:
   - If Vercel says the domain is verified and configured, go on.
   - If it asks for a verification TXT record or a CNAME, stop and tell me exactly what it asks for. Don't change DNS or buy anything.
3. Wait for the certificate, then check these URLs:
   - `https://sonicflow.nathanfennel.com/` returns 200: the SonicFlow home page ("SonicFlow" in the title).
   - `https://sonicflow.nathanfennel.com/docs` returns 200: the docs index.
   - `https://sonicflow.nathanfennel.com/packs/index.json` returns 200, with JSON.
   - `https://sonicflow.nathanfennel.com/no-such-page` returns 404.
   - `https://nathanfennel.com/`, `https://superkidmaker.nathanfennel.com/` and `https://weather.nathanfennel.com/` still answer as before (200, 200 and a 307 redirect).

   The host rewrites for this subdomain are already in the repo's `next.config.ts`, so no code change or redeploy should be needed. If a URL fails, report the status and body. Don't edit the repo.

**Don't:**
- buy a domain;
- change DNS records or nameservers;
- create a new project;
- change other domains, environment variables, or any project setting besides this one domain.

**Report back:** whether the domain was added and verified, its certificate status, and the status code of each URL above.
