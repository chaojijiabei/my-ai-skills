---
name: share-skill-junctions
description: Safely share one local SKILL.md directory and its bundled files across Codex, WorkBuddy, ZCode, TRAE international, and TRAE China on Windows by moving a single physical copy into a shared skills directory and creating verified NTFS Junctions in selected agents' discovery directories. Use when installing a new shared skill, adding another agent to an existing shared skill, or keeping a skill database synchronized across compatible agents.
---

# Share Skill Junctions

Keep one physical skill under `.shared-skills` and expose it through Junctions at compatible agents' normal discovery paths.

## Supported Agents

| Value | User-level skill root |
|---|---|
| `Codex` | `.codex\skills` |
| `WorkBuddy` | `.workbuddy\skills` |
| `ZCode` | `.zcode\skills` |
| `Trae` | `.trae\skills` |
| `TraeCN` | `.trae-cn\skills` |

Use `Trae` for the international edition and `TraeCN` for the China edition. Inspect the user's directories or ask which edition is installed; do not create both by guesswork.

## Workflow

1. Identify the skill name, its authoritative physical copy, and the target agents.
2. Ask the user to close affected agents when the skill may contain an open database or locked file.
3. Inspect every selected agent path and the shared path before changing anything.
4. If multiple independent physical copies exist, stop. Compare them, ask which is authoritative, and preserve the others as backups.
5. Run `scripts/share-skill-junction.ps1`.
6. Verify every selected path reports `LinkType: Junction`, targets the shared directory, and exposes `SKILL.md`.
7. Tell the user to refresh or restart each agent's skill catalog when required.

## Create a New Shared Skill

When the only physical copy is installed under Codex:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File "<skill-directory>\scripts\share-skill-junction.ps1" `
  -SkillName "my-skill" `
  -SourceApp Codex `
  -TargetApps Codex,WorkBuddy,ZCode,Trae
```

For TRAE China, replace `Trae` with `TraeCN`. Set `-SourceApp` to the agent holding the authoritative physical copy.

## Add Agents to an Existing Shared Skill

The same command detects an existing shared directory and creates only missing Junctions:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File "<skill-directory>\scripts\share-skill-junction.ps1" `
  -SkillName "my-skill" `
  -TargetApps Codex,WorkBuddy,ZCode,Trae
```

Use `-UserRoot "C:\Users\<user>"` when a sandbox process reports a temporary user profile. Add `-WhatIf` for a dry run.

## Safety Rules

- Resolve and validate exact absolute paths before moving anything.
- Never overwrite a shared target, physical directory, or unrelated link.
- Never delete an independent copy merely because its skill name matches.
- Roll back newly created Junctions and restore the source when creation fails.
- Treat file-lock errors as a request to close the owning application; never force-close it.
- Request user approval before modifying paths outside the active workspace.
- Share only agents that support compatible `SKILL.md` packages.
- Do not share system or plugin-managed skills unless the user explicitly accepts update risks.
