# Ticket triage — 2026-08-16

Everything still open, with what I actually know about each. Tick one box per
ticket and I'll action the lot in one pass.

- **DONE** — it's already finished, just never marked. I'll archive it.
- **DROP** — not needed / not doing. I'll mark it `[-]` with the reason.
- **UPDATE** — still wanted, but the ticket text is stale or the scope has moved.
  Say what changed.
- **KEEP** — leave it exactly as it is.

Leave all four blank if you want to talk about it instead.

> Where I have a recommendation it's in **bold** at the end of the line. I've
> only made one where I'm reasonably confident — the rest are genuinely yours.

---

## Blocked on the reboot you've deferred

### T-021 — hyprglass + hyprglaze `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

hyprglass is loaded and tuned right now, and `system/load-hyprglass.sh` should
bring it back after a restart — that's the only unverified part. hyprglaze is
already recorded as dropped (the ambient background has always been a Quickshell
shader). **After the reboot, if `hyprctl plugin list` names hyprglass, this is
DONE.**

### T-028 — Boot-to-shell pipeline `[ ]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

I found the autologin gap you asked about and wrote the exact `greetd` change
into the ticket — it needs root so it's yours to apply. Note the ticket's step 2
was wrong: it assumed `getty` autologin, but this box uses greetd. **UPDATE, and
it stays open until a real boot proves the chain.**

---

## The util menu — your stated priority

### T-045 — make every action actually work `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Every `settings.sh get` returns sane JSON, the `hyprctl keyword` → `hyprctl eval`
fix landed, and the arm/confirm gate works (I exercised it while building T-046).
I don't know what, if anything, is still broken here — **you're better placed to
say whether this is DONE.**

### T-047 — activation model and feedback `[ ]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Its visual pass was deliberately held until hyprglass was live. It is now, so
this is unblocked. Worth re-reading before starting — it was scoped when you'd
said "the activate isn't that good", and some of that got fixed under T-045.

### T-048 — Network and Bluetooth as usable lists `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Drill-down lists with per-item submenus are built and committed. Whether the
remainder still matters is a couch judgement I can't make from here.

### T-050 — Play to a WiiM Plus `[ ]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

The WiiM is staged as an AirPlay sink (`be1ac29`). Unfinished as far as the
ticket goes.

### T-046 — Power / Reboot / Reload action row `[-]`
- [ ] reopen anyway

Already closed — you rejected it on sight. Listed only so you know it's handled.
**Leave unticked.**

---

## Long-standing partials

### T-002 — CachyOS base install script `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Written, never run end-to-end. It can only really be tested by rebuilding the
box, which you presumably don't want to do. **DROP or KEEP — "verify by
reinstalling" isn't a task that'll ever get picked up.**

### T-003 — NordVPN setup & configuration `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

The VPN is live, configured, UK, kill-switch on. It's the *script* that's
incomplete. Same question as T-002: the real thing works, so is the script worth
finishing? **Likely DONE-in-practice or DROP.**

### T-004 — VPN quality monitoring & auto-rotate `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

The daemon runs, rotates on a BBC block, and I fixed its latency measurement
today (was reporting 10x reality and pinning the meter at one bar). Still
missing per the ticket: latency-based rotation and a systemd unit — right now
it's started from Hyprland's autostart, so it dies with the session.

### T-007 — Hyprland window rules `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Class regexes were derived from docs rather than captured from live
`hyprctl clients`. The emulator ones (`pcsx2-qt`, `dolphin-emu`) *were* confirmed
live. Finishing this means launching each app once and checking its real class —
cheap, and it's the kind of thing that fails silently.

### T-014 — Media workspace `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Kodi, YouTube, Channel 4, Mubi all have tiles and real icons, and Kodi is
verified launching fullscreen. **Possibly DONE — depends what content you still
wanted here.**

### T-017 — Gaming workspace `[~]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Steam, PCSX2 and Dolphin have tiles, app-specific icons, and window rules
confirmed live. Dolphin is verified launching. **Possibly DONE.**

---

## Not started

### T-029 — Error handling & resilience `[ ]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

Some of this has arrived piecemeal — the Quickshell watchdog, the VPN
reconnect, launch timeouts, the reveal's unconditional end timer. Worth
re-reading to see what's genuinely left.

### T-030 — Performance audit `[ ]`
- [ ] DONE  [ ] DROP  [ ] UPDATE  [ ] KEEP

This is where the one live risk sits: **hyprglass is running at
`blur_strength 3.0` / 3 iterations, above the plugin's own defaults, on an Iris
Plus 640 — and it has only actually been running since today, so that cost has
never been measured.** Blur is the #1 lever in your own optimisation order.
**KEEP, and I'd do this soon.**

---

## Not on the list, but open

Not tickets, so nothing to tick — flagging so they don't get lost.

- **The Rii remote is unverified since today's grab-handover work.** Zero
  `RII-KEY-DETECTED` in the current shell run. One arrow press settles it.
- **VPN is only visible on the home screen** now the bar dot is gone — the
  status block is hidden on the terminal workspaces and while an app is running.
  Not a bug; a question of whether that's fine.
- **`asciiquarium` isn't installed** and the Caer font isn't purchased. Both
  need you, neither blocks anything.
- **ws7 (dev scratch)** is still scaffolding marked "remove when project's
  done". Not yet.
