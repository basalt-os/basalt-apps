// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// Turns the status document of basalt-security-status (machine-readable,
// English identifiers) and the ledger's status into the items the
// Security page shows, in the person's language: a title, a one-line
// summary, what it is, why it matters, what to do, the facts behind the
// verdict and the actions the shell can carry out after confirmation.
//
// Item: { id, icon, title, level, summary, what, why, todo, facts: [{label,
// value, mono}], technical: [{label, value}], actions: [{kind, label, icon,
// primary, text, system} or {kind: "propose", label, icon, calls, request,
// hint}], and once accepted: acceptedLevel, acceptedBy, acceptedAt }
QtObject {
    id: it

    // Actions (see ProposalButton). An "ask" opens the shell's command bar
    // with a question and runs it: `system` is the exact request for the
    // system assistant (its read commands, or storing one of its proposals,
    // which the person then applies through the approval gate); without
    // it the assistant understands `text` itself. No confirmation is needed
    // to open the bar: it changes nothing.
    function ask(label, icon, text, system, primary) {
        return { kind: "ask", label: label, icon: icon, text: text, system: system || [], primary: primary === true };
    }

    //: Button: opens the shell's command bar, where the system assistant answers.
    function askAction(text, system) {
        return [ask(qsTr("Ask the assistant"), "spark", text, system, false)];
    }

    // The items whose warning an administrator may accept (the assistant
    // accepts no others: never SELinux, updates or snapshots).
    readonly property var acceptable: ["encryption", "secure_boot", "tpm", "audit", "ledger"]

    // "I accept this risk" and "Review again": the item's state and actions
    // once the status document says who accepted it and when. An accepted
    // warning gets its own level, "accepted" (not counted as needing
    // attention); a problem is never hidden by an acceptance.
    function withAcceptance(item, accepted) {
        if (acceptable.indexOf(item.id) < 0)
            return item;
        const a = accepted ? accepted[item.id] : undefined;
        const warn = item.level === "attention" || item.level === "info";
        if (a && warn) {
            item.acceptedLevel = item.level;
            item.level = "accepted";
            item.acceptedBy = a.by;
            item.acceptedAt = a.at;
            //: Fact on an accepted security item. %1 is a date and time, %2 an account name.
            item.facts = [{ label: qsTr("Risk accepted"), value: qsTr("%1, by %2").arg(Fmt.dateTime(a.at)).arg(a.by) }].concat(item.facts);
            //: What to do on an accepted security item.
            item.todo = qsTr("You accepted this risk, so it is not counted as needing attention. The explanation above still applies. Choose Review again to count it again.");
            item.actions = [ask(qsTr("Review again"), "refresh",
                                //: The question the command bar runs for "Review again". %1 is the item's title.
                                qsTr("Count \"%1\" as a warning again").arg(item.title), ["security", "review", item.id], false)];
            return item;
        }
        if (warn && item.level !== "good")
            item.actions = item.actions.concat([ask(qsTr("I accept this risk"), "accepted",
                                //: The question the command bar runs for "I accept this risk". %1 is the item's title.
                                qsTr("Accept the risk of \"%1\"").arg(item.title), ["security", "accept", item.id], false)]);
        return item;
    }

    function modeLabel(m) {
        switch (m) {
        //: SELinux mode: rules are applied.
        case "enforcing": return qsTr("Enforcing (rules applied)");
        //: SELinux mode: rule breaks are only logged.
        case "permissive": return qsTr("Permissive (only logged, not stopped)");
        //: SELinux mode: switched off.
        case "disabled": return qsTr("Disabled");
        default: return qsTr("Unknown");
        }
    }

    function selinux(s) {
        const x = s.selinux || {};
        let summary;
        switch (x.mode) {
        case "enforcing":
            summary = (x.level === "good")
                ? qsTr("On: every app and agent can only reach what it is allowed to.")
                : qsTr("On now, but set to be off after the next restart.");
            break;
        case "permissive":
            summary = qsTr("Only watching: forbidden access is noted but not stopped.");
            break;
        case "disabled":
            summary = qsTr("Off: apps and agents are not kept apart.");
            break;
        default:
            summary = qsTr("The app could not read the SELinux state.");
        }
        const facts = [{ label: qsTr("Mode now"), value: modeLabel(x.mode) }];
        if (x.configured)
            facts.push({ label: qsTr("After a restart"), value: modeLabel(x.configured) });
        if (x.policy)
            facts.push({ label: qsTr("Rule set"), value: x.policy, mono: true });
        return {
            id: "selinux", icon: "shield", level: x.level || "unknown",
            //: Security item title. SELinux is a name, keep it.
            title: qsTr("App protection (SELinux)"),
            summary: summary,
            what: qsTr("SELinux is a set of rules built into the system. Every program gets a label, and the rules say what each label may open, change or connect to."),
            why: qsTr("If an app or an AI agent goes wrong or is tricked, SELinux keeps it away from your keys, your other projects and the system's settings. Basalt OS relies on it to keep agents in their place."),
            todo: x.level === "good"
                ? qsTr("Nothing to do.")
                : qsTr("Ask an administrator to set SELinux back to enforcing (SELINUX=enforcing in /etc/selinux/config) and to restart the computer. The assistant can explain the steps."),
            facts: facts, technical: [],
            actions: x.level === "good" ? [] : askAction(qsTr("Why is SELinux not protecting the system, and how do I turn it back on?"), ["status"])
        };
    }

    function trustLabel(t) {
        switch (t) {
        case "microsoft": return qsTr("Microsoft's certificate authority (the usual setting on PCs; Basalt OS starts through Fedora's signed loader)");
        case "basalt": return qsTr("Basalt OS keys only");
        case "custom": return qsTr("The owner's own keys");
        case "none": return qsTr("No keys");
        default: return qsTr("Unknown");
        }
    }

    function secureBoot(s) {
        const x = s.secure_boot || {};
        let summary, todo;
        switch (x.state) {
        case "on":
            summary = qsTr("On: the computer only starts software signed by keys it trusts.");
            todo = qsTr("Nothing to do.");
            break;
        case "off":
            summary = qsTr("Off: the computer would start any software, even a tampered one.");
            todo = qsTr("Turn Secure Boot on in the computer's firmware settings (often opened with F2, F10 or Delete right after power on). The disk may then ask for your recovery key once; after that an administrator runs basalt-tpm reenroll so it unlocks by itself again.");
            break;
        case "setup_mode":
            summary = qsTr("In setup mode: anyone at this computer could replace its keys.");
            todo = qsTr("Restore the firmware's keys in its settings (often called \"Restore factory keys\"), so that the keys can no longer be replaced.");
            break;
        case "not_uefi":
            summary = qsTr("Not available: this computer starts in the older BIOS mode.");
            todo = qsTr("If the computer supports UEFI, switching to it allows Secure Boot. That needs a reinstall.");
            break;
        default:
            summary = qsTr("The app could not read the Secure Boot state.");
            todo = qsTr("Nothing to do here; check again later.");
        }
        const stateLabel = {
            "on": qsTr("On"), "off": qsTr("Off"),
            //: Secure Boot state: the firmware accepts new keys from anyone.
            "setup_mode": qsTr("Setup mode"),
            "not_uefi": qsTr("Not available (BIOS)")
        }[x.state] || qsTr("Unknown");
        const facts = [{ label: qsTr("State"), value: stateLabel }];
        if (x.trust)
            facts.push({ label: qsTr("Trusted signers"), value: trustLabel(x.trust) });
        if (x.platform_key_owner)
            facts.push({ label: qsTr("Platform key owner"), value: x.platform_key_owner });
        if (x.basalt_ca_enrolled !== undefined)
            facts.push({ label: qsTr("Basalt driver key enrolled"),
                         value: x.basalt_ca_enrolled ? qsTr("Yes") : qsTr("No (needed only for drivers built by Basalt OS)") });
        if (x.lockdown)
            facts.push({ label: qsTr("Kernel lockdown"), value: x.lockdown, mono: true });
        if (x.modules_signed !== undefined)
            facts.push({ label: qsTr("Drivers must be signed"), value: Fmt.yesNo(x.modules_signed) });
        const tech = [];
        if (x.pk) tech.push({ label: qsTr("Platform key (PK)"), value: x.pk.join("\n") });
        if (x.kek) tech.push({ label: qsTr("Key exchange keys (KEK)"), value: x.kek.join("\n") });
        if (x.db) tech.push({ label: qsTr("Allowed signers (db)"), value: x.db.join("\n") });
        if (x.moks) tech.push({ label: qsTr("Machine owner keys (MOK)"), value: x.moks.join("\n") });
        return {
            id: "secure_boot", icon: "boot", level: x.level || "unknown",
            title: qsTr("Secure Boot"),
            summary: summary,
            what: qsTr("Secure Boot is a check the computer's firmware makes before the system starts: it runs only boot software signed with a trusted key."),
            why: qsTr("It stops malware that hides in the start of the computer, where no app can see it. The disk encryption depends on it too: the security chip unlocks the disk only when Secure Boot is in the expected state."),
            todo: todo, facts: facts, technical: tech,
            actions: x.level === "good" ? [] : askAction(qsTr("How do I turn Secure Boot on for this computer?"), [])
        };
    }

    function unlockLabel(u) {
        switch (u) {
        case "tpm2": return qsTr("The security chip, when the computer starts unchanged");
        case "tang": return qsTr("A key server on your network (Tang)");
        case "tpm2+tang": return qsTr("The security chip and a key server on your network, both needed");
        case "passphrase": return qsTr("A key typed at every start");
        default: return qsTr("Unknown");
        }
    }

    function pcrList(p) {
        if (!p || p.length === 0)
            return "";
        if (p.length === 1 && p[0] === 7)
            //: The TPM checks only PCR 7, which records the Secure Boot state.
            return qsTr("Secure Boot state (PCR 7)");
        return "PCR " + p.join(", ");
    }

    function tpm(s) {
        const x = s.tpm || {};
        const enc = s.encryption || {};
        const encrypted = enc.root && enc.root.encrypted;
        let summary, todo;
        if (x.present && x.disk_unlock) {
            summary = qsTr("Present, and it unlocks your disk at start only when the system is unchanged.");
            todo = qsTr("Nothing to do. Keep your recovery key in a safe place: you need it if the chip ever refuses.");
        } else if (x.present && encrypted) {
            summary = qsTr("Present, but not used: the disk asks for a key at every start.");
            todo = qsTr("An administrator can let the chip unlock the disk with basalt-tpm reenroll.");
        } else if (x.present) {
            summary = qsTr("Present. The disk is not encrypted, so there is nothing for it to unlock.");
            todo = qsTr("See Disk encryption.");
        } else {
            summary = qsTr("No security chip was found: the disk cannot unlock by itself.");
            todo = qsTr("Nothing to do. Some computers have a TPM that is turned off in the firmware settings.");
        }
        const facts = [{ label: qsTr("Security chip"), value: x.present ? qsTr("Present (TPM %1)").arg(x.version || "2.0") : qsTr("Not found") },
                       { label: qsTr("Unlocks the disk"), value: Fmt.yesNo(x.disk_unlock) }];
        if (x.pcrs && x.pcrs.length)
            facts.push({ label: qsTr("Bound to"), value: pcrList(x.pcrs) });
        return {
            id: "tpm", icon: "chip", level: x.level || "unknown",
            title: qsTr("Security chip (TPM)"),
            summary: summary,
            what: qsTr("The TPM is a small security chip in the computer. It keeps a secret and gives it back only when the computer starts in the expected, unmodified way."),
            why: qsTr("Basalt OS keeps the disk key in it, tied to the Secure Boot state. If someone changes how the computer starts, the chip refuses and the disk stays locked until the recovery key is typed. The activity record's exports are signed with a key the chip holds, too."),
            todo: todo, facts: facts, technical: [],
            actions: x.level === "good" ? [] : askAction(qsTr("Why is the security chip not unlocking my disk?"), ["status"])
        };
    }

    function scopeSummary(sc) {
        switch (sc) {
        case "full": return qsTr("The whole system and your files are encrypted.");
        case "home_only": return qsTr("Only your personal files are encrypted; the system is not.");
        case "system_only": return qsTr("The system is encrypted, but the separate disk with your files is not.");
        case "none": return qsTr("Not encrypted: anyone who takes the disk can read your files.");
        default: return qsTr("The app could not tell which disks are encrypted.");
        }
    }

    function volumeFacts(label, v, facts) {
        if (!v)
            return;
        facts.push({ label: label, value: v.encrypted ? qsTr("Encrypted (%1)").arg((v.format || "").toUpperCase()) : qsTr("Not encrypted") });
        if (v.encrypted) {
            facts.push({ label: qsTr("Unlocks with"), value: unlockLabel(v.unlock) });
            facts.push({ label: qsTr("Recovery key"), value: v.recovery_key ? qsTr("Yes, set up") : qsTr("No") });
        }
    }

    function encryption(s) {
        const x = s.encryption || {};
        const facts = [];
        volumeFacts(qsTr("System and files"), x.root, facts);
        //: The separate /home file system, where people's files live.
        volumeFacts(qsTr("Personal files (/home)"), x.home, facts);
        const tech = [];
        if (x.root && x.root.key_slots)
            tech.push({ label: qsTr("Key slots in use"), value: Fmt.num(x.root.key_slots) });
        return {
            id: "encryption", icon: "lock", level: x.level || "unknown",
            title: qsTr("Disk encryption"),
            summary: scopeSummary(x.scope),
            what: qsTr("Encryption scrambles everything written to the disk. Without the key nobody can read it, even with the disk taken out of the computer."),
            why: qsTr("A lost or stolen computer then gives nothing away. With the security chip, the disk still unlocks by itself when the computer starts normally."),
            todo: x.scope === "full" ? qsTr("Nothing to do. Keep your recovery key safe and away from the computer.")
                : qsTr("Encryption is chosen when Basalt OS is installed. To encrypt this computer, back up your files and install again with encryption on, the installer's default."),
            facts: facts, technical: tech, actions: []
        };
    }

    // checkSentence: the system assistant's last check for updates in the
    // words of Settings, Updates (basalt-shell UpdatesSettings.qml).
    function checkSentence(k) {
        switch (k.state) {
        case "running": return qsTr("Checking for updates now");
        case "incomplete": return qsTr("The last check did not finish");
        case "offline": return qsTr("Not fully checked");
        case "failed": return qsTr("Updates could not be fully checked");
        case "never": return qsTr("Not checked yet on this computer.");
        }
        return k.stale ? qsTr("Not checked for %n day(s)", "", k.age_days) : qsTr("Basalt OS is up to date");
    }

    function updates(s) {
        const x = s.updates || {};
        const k = x.check || null;
        let summary, todo;
        if (x.state === "available") {
            summary = qsTr("%n update(s) waiting to be installed.", "", x.count);
            todo = qsTr("Install them soon. Basalt OS takes a snapshot first, so an update can always be undone. Install them from Settings, Updates.");
            if (k && k.state !== "ok")
                todo += " " + qsTr("Some software sources could not be checked, so more updates may be waiting.");
        } else if (x.state === "current" && x.level === "good") {
            summary = k ? qsTr("Basalt OS is up to date") : qsTr("Up to date.");
            todo = qsTr("Nothing to do. Updates are checked every few hours.");
        } else if (x.state === "current") {
            summary = qsTr("No updates found, but the last check was %n day(s) ago.", "", Math.max(0, Fmt.daysSince(x.as_of || x.checked)));
            todo = qsTr("Check now, with the computer online, so the package information can refresh.");
        } else if (k && x.state === "stale") {
            summary = checkSentence(k);
            todo = qsTr("Updates are checked once a day while the computer is on and connected. Check now to be sure.");
        } else if (k && x.state === "checking") {
            summary = checkSentence(k);
            todo = qsTr("Nothing to do: the result shows here when the check ends.");
        } else if (k && x.state === "incomplete") {
            summary = checkSentence(k);
            todo = qsTr("It stopped before every software source was checked, so nothing counts as checked. Check again.");
        } else if (k && x.state === "offline") {
            summary = checkSentence(k);
            todo = qsTr("At the last check, some software sources did not answer: no connection, a server error or a network sign-in page. That is normal for a while; updates are checked again on their own, and this page says more if it lasts.");
        } else if (k && x.state === "not_checked") {
            summary = checkSentence(k);
            todo = k.clock ? qsTr("Check that the date and time of this computer are right, then try again.")
                           : qsTr("Some software sources could not be checked. Settings, Updates says which and why.");
        } else if (k && x.state === "never") {
            summary = checkSentence(k);
            todo = qsTr("Updates are checked a few minutes after start and then every few hours. Check now to look at once.");
        } else if (x.state === "not_known") {
            // No package information was downloaded yet: nothing was
            // checked, so no failure and no "last checked" time.
            summary = qsTr("Not known yet: the package information has not been downloaded yet.");
            todo = qsTr("Updates are checked a few minutes after start and then every few hours. Check now to look at once.");
        } else {
            summary = x.error ? qsTr("The last check for updates failed.") : qsTr("Not checked yet.");
            todo = qsTr("Updates are checked a few minutes after start and then every few hours. Check now to look at once.");
        }
        const facts = [];
        if (x.state === "available")
            facts.push({ label: qsTr("Waiting"), value: Fmt.num(x.count) });
        if (k) {
            facts.push({ label: qsTr("Last check"), value: checkSentence(k) });
            facts.push({ label: qsTr("Last successful check"),
                         value: k.last_ok ? qsTr("%1 (%2)").arg(Fmt.dateTime(k.last_ok)).arg(Fmt.ago(k.last_ok)) : qsTr("No successful check on this computer yet.") });
            const ids = (k.failed || []).map(f => f.id === "*" ? qsTr("every software source") : f.id);
            if (ids.length > 0)
                facts.push({ label: qsTr("Could not be checked"), value: ids.join(", ") });
            if (k.failed_other > 0)
                facts.push({ label: qsTr("Other sources not checked"), value: Fmt.num(k.failed_other) });
        } else if (x.checked)
            facts.push({ label: qsTr("Last checked"), value: qsTr("%1 (%2)").arg(Fmt.dateTime(x.checked)).arg(Fmt.ago(x.checked)) });
        if (x.metadata)
            facts.push({ label: qsTr("Package information from"), value: Fmt.dateTime(x.metadata) });
        if (x.last_update)
            facts.push({ label: qsTr("Last install or update"), value: qsTr("%1 (%2)").arg(Fmt.dateTime(x.last_update)).arg(Fmt.ago(x.last_update)) });
        const tech = [];
        if (x.packages && x.packages.length) {
            const lines = [];
            for (let i = 0; i < Math.min(x.packages.length, 40); i++)
                lines.push(x.packages[i].name + " " + x.packages[i].version + "  (" + x.packages[i].repo + ")");
            tech.push({ label: qsTr("Packages"), value: lines.join("\n"), mono: true });
        }
        if (x.error)
            tech.push({ label: qsTr("Error"), value: x.error, mono: true });
        if (k) {
            const lines = ["state: " + k.state + (k.stale ? " (stale)" : ""), "at: " + (k.at || "-"), "last_ok: " + (k.last_ok || "-")];
            for (const f of (k.failed || []))
                lines.push(f.id + ": " + (f.cause || "other"));
            tech.push({ label: qsTr("Check for updates"), value: lines.join("\n"), mono: true });
        }
        //: Button: check for updates now (refreshes the package lists; installs nothing).
        let actions = [ask(qsTr("Check now"), "refresh", qsTr("Check for updates now"), ["updates", "check"], x.state !== "available")];
        if (x.state === "available" && ShellActions.has("system.update"))
            actions.unshift({ kind: "propose", label: qsTr("Install updates"), icon: "download", primary: true,
                              calls: [{ action: "system.update", args: {} }],
                              request: qsTr("Security and Activity asks to install the waiting updates."), hint: "" });
        else if (x.state === "available")
            actions.unshift(ask(qsTr("See the updates"), "download", qsTr("Which updates are waiting?"), ["updates"], true));
        return {
            id: "updates", icon: "download", level: x.level || "unknown",
            title: qsTr("Updates"),
            summary: summary,
            what: qsTr("Updates fix security problems and bugs in the system and its apps."),
            why: qsTr("Most attacks use problems that already have a fix. Installing updates soon closes that door."),
            todo: todo, facts: facts, technical: tech, actions: actions
        };
    }

    function categoryLabel(c) {
        switch (c) {
        case "agent-confinement": return qsTr("Agent confinement");
        case "network-egress": return qsTr("Network limits");
        case "ledger-integrity": return qsTr("Activity record integrity");
        case "confirmation-boundary": return qsTr("Confirmation step");
        case "prompt-injection": return qsTr("Hostile content (prompt injection)");
        default: return c;
        }
    }

    function audit(s) {
        const x = s.audit || {};
        let summary, todo;
        const when = Fmt.date(x.generated);
        switch (x.state) {
        case "passed":
            summary = x.level === "good"
                ? qsTr("Last run on %1: %n check(s) passed, none failed.", "", x.pass).arg(when)
                : qsTr("All checks passed, but the last run was %n day(s) ago.", "", x.age_days);
            todo = x.level === "good" ? qsTr("Nothing to do. Run it again after big changes.")
                : qsTr("Run the audit again: it takes a few minutes.");
            break;
        case "failed":
            summary = qsTr("Last run on %1: %n check(s) failed.", "", x.fail).arg(when);
            todo = qsTr("A failed check means a protection did not hold. Ask the assistant about it, and report it as the suite's SECURITY.md describes.");
            break;
        case "selftest":
            summary = qsTr("The last run only tested the audit suite itself: the Basalt services were missing.");
            todo = qsTr("Run it again on this computer with the Basalt services running.");
            break;
        default:
            summary = qsTr("Not run on this computer yet.");
            todo = qsTr("Run it: it takes a few minutes, runs as its own account with fake test data and changes none of your files. If it is not installed yet, it is installed first from the Basalt repositories. This page shows the newest result.");
        }
        const facts = [];
        if (x.state !== "none" && x.state) {
            facts.push({ label: qsTr("Run on"), value: Fmt.dateTime(x.generated) });
            facts.push({ label: qsTr("Passed"), value: Fmt.num(x.pass) });
            facts.push({ label: qsTr("Failed"), value: Fmt.num(x.fail) });
            facts.push({ label: qsTr("Not run"), value: Fmt.num(x.not_run) });
            const cats = x.categories || [];
            for (let i = 0; i < cats.length; i++)
                facts.push({ label: categoryLabel(cats[i].name),
                             //: Audit results of one category: passed, failed, not run counts.
                             value: qsTr("%1 passed, %2 failed, %3 not run").arg(Fmt.num(cats[i].pass)).arg(Fmt.num(cats[i].fail)).arg(Fmt.num(cats[i].not_run)) });
        }
        const tech = [];
        if (x.suite_version)
            tech.push({ label: qsTr("Suite version"), value: x.suite_version, mono: true });
        if (x.mode)
            tech.push({ label: qsTr("Mode"), value: x.mode, mono: true });
        if (x.failed && x.failed.length) {
            const lines = [];
            for (let i = 0; i < x.failed.length; i++)
                lines.push(x.failed[i].id + (x.failed[i].title ? "  " + x.failed[i].title : ""));
            tech.push({ label: qsTr("Failed checks"), value: lines.join("\n"), mono: true });
        }
        return {
            id: "audit", icon: "audit", level: x.level || "unknown",
            title: qsTr("Security audit"),
            summary: summary,
            what: qsTr("The AI audit suite is a public set of tests. Like an attacker would, it tries to get around the protections for AI agents: their confinement, their network limits, the activity record and the confirmation step."),
            why: qsTr("It shows with evidence, not promises, that the protections hold on this computer."),
            todo: todo, facts: facts, technical: tech,
            //: Button: runs the AI audit suite (through the assistant; the person approves it).
            actions: x.level === "good" ? [] : [ask(qsTr("Run audit"), "audit", qsTr("Run the security audit on this computer"), ["security", "audit"], true)]
                     .concat(x.state === "failed" ? askAction(qsTr("Which security audit checks failed, and what does it mean?"), []) : [])
        };
    }

    // Names people know for some packages (a Basalt app, the desktop);
    // other packages keep their name.
    function packageName(n) {
        switch (n) {
        case "basalt-security-activity": return qsTr("Security and Activity");
        case "basalt-shell": return qsTr("the Basalt desktop");
        case "basalt-desktop": return qsTr("the Basalt desktop");
        case "basalt-assistant": return qsTr("the system assistant");
        case "basalt-audit-suite": return qsTr("the AI audit suite");
        case "kernel":
        case "kernel-core": return qsTr("the Linux kernel");
        default: return n;
        }
    }

    // A snapshot in one sentence: the package change or assistant change
    // it was taken around (the helper reads the dnf command line), else
    // its own description.
    function snapshotChange(r) {
        const c = r.change;
        if (!c)
            return r.description || qsTr("No description");
        if (c.action === "apply")
            //: Snapshot around a change the system assistant applied. %1 is its id (p-1a2b3c).
            return qsTr("Before and after the assistant's change %1").arg(c.proposal);
        const pk = c.packages || [];
        const first = pk.length > 0 ? packageName(pk[0]) : "";
        const more = Math.max(0, (c.count || 0) - 1);
        if (first === "") {
            switch (c.action) {
            case "upgrade": return qsTr("Updated the system");
            case "distro-sync": return qsTr("Brought the system in line with its repositories");
            case "offline": return qsTr("Installed updates at start");
            default: return qsTr("Changed software");
            }
        }
        switch (c.action) {
        //: A snapshot: %1 is a program or package name; %n how many more.
        case "install": return more > 0 ? qsTr("Installed %1 and %n more", "", more).arg(first) : qsTr("Installed %1").arg(first);
        case "remove": return more > 0 ? qsTr("Removed %1 and %n more", "", more).arg(first) : qsTr("Removed %1").arg(first);
        case "upgrade": return more > 0 ? qsTr("Updated %1 and %n more", "", more).arg(first) : qsTr("Updated %1").arg(first);
        case "downgrade": return more > 0 ? qsTr("Went back to an older %1 and %n more", "", more).arg(first) : qsTr("Went back to an older %1").arg(first);
        case "reinstall": return more > 0 ? qsTr("Reinstalled %1 and %n more", "", more).arg(first) : qsTr("Reinstalled %1").arg(first);
        //: dnf mark: the package is kept as chosen by the person (or not). No files change.
        case "mark": return more > 0 ? qsTr("Marked %1 and %n more as installed by you", "", more).arg(first) : qsTr("Marked %1 as installed by you").arg(first);
        default: return more > 0 ? qsTr("Changed %1 and %n more", "", more).arg(first) : qsTr("Changed %1").arg(first);
        }
    }

    function snapshots(s) {
        const x = s.snapshots || {};
        let summary;
        switch (x.state) {
        case "available":
            summary = qsTr("%n snapshot(s) kept; the newest is from %1.", "", x.count).arg(Fmt.dateTime(x.latest ? x.latest.date : ""));
            break;
        case "none":
            summary = qsTr("Set up, but no snapshot was taken yet.");
            break;
        case "not_configured":
            summary = qsTr("Not set up: updates cannot be undone.");
            break;
        default:
            summary = qsTr("The app could not read the snapshot list.");
        }
        const facts = [];
        if (x.count !== undefined && x.state === "available")
            facts.push({ label: qsTr("Kept"), value: Fmt.num(x.count) });
        const recent = x.recent || [];
        for (let i = 0; i < recent.length; i++) {
            const r = recent[i];
            facts.push({ label: r.post ? qsTr("Snapshots %1 and %2").arg(r.number).arg(r.post) : qsTr("Snapshot %1").arg(r.number),
                         value: qsTr("%1: %2").arg(Fmt.dateTime(r.date)).arg(snapshotChange(r)) });
        }
        return {
            id: "snapshots", icon: "history", level: x.level || "unknown",
            title: qsTr("Snapshots"),
            summary: summary,
            what: qsTr("A snapshot is a saved copy of the system at one moment. Basalt OS takes one before and after every update, and at start."),
            why: qsTr("If an update breaks something, the system can go back to a snapshot in one step, from the running system or from the start menu."),
            todo: x.state === "available"
                ? qsTr("Nothing to do. To go back, ask the assistant, or choose \"Basalt OS snapshots\" in the start menu when the computer starts.")
                : qsTr("Ask an administrator to set up snapshots (the basalt-snapshots package)."),
            facts: facts, technical: [],
            actions: askAction(qsTr("What changed in my recent snapshots, and how do I go back to one?"), ["snapshots"])
        };
    }

    function keyKindLabel(k) {
        switch (k) {
        case "tpm": return qsTr("Held by the security chip (cannot be copied off this computer)");
        case "software":
        case "development": return qsTr("Stored on disk (no security chip): anyone with administrator rights could sign with it");
        case "none": return qsTr("None: signed exports are not possible");
        default: return qsTr("Unknown");
        }
    }

    // The ledger's own state (op "status" and the last "verify").
    function ledger(st, verify) {
        if (!st) {
            return {
                id: "ledger", icon: "activity", level: "unknown",
                title: qsTr("Activity record"),
                summary: qsTr("The activity record service did not answer."),
                what: ledgerWhat(), why: ledgerWhy(),
                todo: qsTr("Ask an administrator to check the basalt-ledger service."),
                facts: [], technical: [], actions: askAction(qsTr("Is the activity record service running?"), ["status"])
            };
        }
        let level = st.key_kind === "tpm" ? "good" : "attention";
        let summary = st.key_kind === "tpm"
            ? qsTr("Recording. Exports are signed with a key the security chip holds.")
            : qsTr("Recording. Exports are signed with a key stored on disk.");
        if (verify && !verify.ok) {
            level = "problem";
            summary = qsTr("The integrity check failed: the record was changed or damaged.");
        }
        const facts = [{ label: qsTr("Records so far"), value: Fmt.num(st.head_seq) },
                       { label: qsTr("Signing key"), value: keyKindLabel(st.key_kind) },
                       { label: qsTr("Kept for"), value: st.retention === "forever" ? qsTr("Forever") : st.retention }];
        if (verify)
            facts.push({ label: qsTr("Integrity check"), value: verify.ok ? qsTr("Intact (checked %1)").arg(Fmt.time(verify.at)) : qsTr("Failed") });
        const tech = [{ label: qsTr("Key id"), value: st.key_id || "", mono: true },
                      { label: qsTr("Chain head"), value: st.head_hash || "", mono: true }];
        if (st.key_note)
            tech.push({ label: qsTr("Key note"), value: st.key_note });
        return {
            id: "ledger", icon: "activity", level: level,
            title: qsTr("Activity record"),
            summary: summary, what: ledgerWhat(), why: ledgerWhy(),
            todo: level === "good" ? qsTr("Nothing to do. Open Activity to see what happened, check integrity or export a signed copy.")
                : (level === "problem" ? qsTr("Export a signed copy now and contact an administrator: the record shows where it was changed.")
                   : qsTr("Nothing urgent. On a computer with a security chip, exports are signed by the chip.")),
            facts: facts, technical: tech,
            actions: level === "problem" ? askAction(qsTr("The activity record failed its integrity check. What should I do?"), []) : []
        };
    }

    function ledgerWhat() {
        return qsTr("Basalt OS writes what AI agents, the assistant, administrators and the system do into one record that can only grow: each entry is linked to the previous one, so a change or a deletion shows.");
    }
    function ledgerWhy() {
        return qsTr("You can see what an agent did, prove it with a signed export, and notice if someone tried to hide something.");
    }

    // All items, problems first, then attention, unknown, info, accepted, good.
    function build(s, ledgerStatus, verify) {
        if (!s)
            return [];
        const list = [selinux(s), secureBoot(s), tpm(s), encryption(s), updates(s), audit(s), snapshots(s), ledger(ledgerStatus, verify)];
        return list.map(i => withAcceptance(i, s.accepted));
    }

    function rank(level) {
        return { "problem": 0, "attention": 1, "unknown": 2, "info": 3, "accepted": 4, "good": 5 }[level] ?? 2;
    }
}
