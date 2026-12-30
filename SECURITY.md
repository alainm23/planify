# Security Policy

## Supported versions

Security fixes are made for the latest release, published on [Flathub](https://flathub.org/apps/io.github.alainm23.planify).
Older versions don't get fixes, so please update before reporting.

## Reporting a vulnerability

Please don't open a public issue for a security problem.

Report it privately through [GitHub's private vulnerability reporting](https://github.com/alainm23/planify/security/advisories/new),
or by email to alainmh23@gmail.com.

Include:

- The Planify version and how it's installed (Flathub, nightly, distribution package, built from source).
- The account type involved, if any (Todoist, Nextcloud, CalDAV, Nextcloud Deck, Google Tasks).
- Steps to reproduce and what an attacker could do.

You'll get an answer within a week. Planify is maintained by one person in their free time, so a fix may take longer;
I'll keep you updated and credit you in the release notes unless you'd rather not be named.

## Scope

In scope:

- Leaks of account credentials or tokens, for example in logs, backups or exported files.
- Problems in how Planify talks to sync servers, such as accepting invalid TLS certificates.
- Malicious data from a server, a backup or an imported file that makes Planify crash, run code or overwrite files.
- Flatpak permissions that are broader than needed.

Out of scope:

- Problems in Todoist, Nextcloud, Google or other services themselves. Please report those to them.
- Attacks that need someone who already has access to your user account or your unlocked session.
