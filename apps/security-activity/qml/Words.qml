// SPDX-License-Identifier: Apache-2.0
pragma Singleton

import QtQuick
import Basalt.Ui

// Words for ledger records: who acted, the result, the severity and the
// sentence. In English the app shows the sentence basalt-ledger itself
// writes for each record (its plain-English templates are the reference).
// In other languages it builds the same sentence from a translated
// template; records it has no template for keep the ledger's English.
QtObject {
    id: w

    // Who: agent, assistant, admin, system.
    function who(r) {
        switch (r.producer) {
        case "basalt-agent":
        case "basalt-resolver":
            return "agent";
        case "basalt-assistant":
            return "assistant";
        case "polkit":
        case "pkexec":
        case "sudo":
        case "basalt-agent-grant":
            return "admin";
        case "login":
            return r.event === "auth.failure" ? "admin" : "system";
        case "selinux":
            // A denial during an agent session is the agent's.
            return r.session ? "agent" : "system";
        case "basalt-shell":
            return (r.subject && r.subject.profile) ? "agent" : "admin";
        default:
            return "system";
        }
    }

    function whoLabel(k) {
        switch (k) {
        //: Who did something: an AI agent session.
        case "agent": return qsTr("Agent");
        //: Who did something: the system assistant.
        case "assistant": return qsTr("Assistant");
        //: Who did something: a person using administrator rights.
        case "admin": return qsTr("Administrator");
        //: Who did something: the system itself.
        default: return qsTr("System");
        }
    }

    function whoIcon(k) {
        switch (k) {
        case "agent": return "robot";
        case "assistant": return "spark";
        case "admin": return "key";
        default: return "gear";
        }
    }

    // The actor's name for the list: the agent profile, the user.
    function actor(r) {
        const k = who(r);
        const d = r.data || {};
        if (k === "agent" && r.subject && r.subject.profile)
            return qsTr("Agent %1").arg(r.subject.profile);
        if (k === "admin" && d.user)
            return d.user;
        return whoLabel(k);
    }

    function outcomeLabel(o) {
        switch (o) {
        //: Result of a recorded event: it happened.
        case "ok": return qsTr("Done");
        //: Result of a recorded event: it was permitted.
        case "allowed": return qsTr("Allowed");
        //: Result of a recorded event: it was stopped.
        case "denied": return qsTr("Refused");
        //: Result of a recorded event: it failed.
        case "error": return qsTr("Failed");
        default: return o || "";
        }
    }

    function outcomeLevel(o) {
        switch (o) {
        case "denied": return "attention";
        case "error": return "problem";
        default: return "good";
        }
    }

    function severityLabel(s) {
        switch (s) {
        case "info": return qsTr("Information");
        case "notice": return qsTr("Notice");
        case "warning": return qsTr("Warning");
        case "critical": return qsTr("Critical");
        default: return s || "";
        }
    }

    // Badge colors: only warnings and critical records stand out; the
    // everyday ones stay neutral.
    function severityLevel(s) {
        switch (s) {
        case "warning": return "attention";
        case "critical": return "problem";
        default: return "unknown";
        }
    }

    function modeLabel(m) {
        switch (m) {
        //: An agent session run inside a container.
        case "container": return qsTr("container");
        //: An agent session run on the host in its own SELinux domain.
        case "native": return qsTr("native");
        default: return m || "?";
        }
    }

    // ~/x for projects under a home directory.
    function shortPath(p) {
        if (!p)
            return "?";
        const parts = p.split("/");
        if (parts.length > 3 && parts[1] === "home")
            return "~/" + parts.slice(3).join("/");
        return p;
    }

    function agentName(r) {
        const s = r.subject || {};
        if (s.profile && r.session)
            return qsTr("Agent %1 (%2)").arg(s.profile).arg(r.session);
        if (s.profile)
            return qsTr("Agent %1").arg(s.profile);
        if (s.app)
            return s.app;
        if (r.session)
            return qsTr("Session %1").arg(r.session);
        return qsTr("A program");
    }

    function v(x) {
        if (x === undefined || x === null || x === "")
            return "?";
        if (Array.isArray(x))
            return x.join(", ");
        if (typeof x === "number")
            return Fmt.num(x);
        if (typeof x === "boolean")
            return Fmt.yesNo(x);
        return "" + x;
    }

    function keyKind(k) {
        switch (k) {
        case "tpm": return qsTr("security chip");
        case "software":
        case "development": return qsTr("software");
        default: return k || "?";
        }
    }

    // The sentence for a record in the person's language.
    function sentence(r) {
        if (!AppInfo.translated)
            return r.text || "";
        const t = translated(r);
        return t !== "" ? t : (r.text || "");
    }

    function translated(r) {
        const d = r.data || {};
        const a = agentName(r);
        const o = r.outcome;
        if (r.producer === "basalt-assistant" || r.event.indexOf("assistant.") === 0) {
            //: A record written by the system assistant; %1 is the assistant's own text (it may stay in English).
            return d.text ? qsTr("Assistant: %1").arg(d.text) : qsTr("The assistant recorded \"%1\"").arg(r.event);
        }
        switch (r.event) {
        case "session.start":
            //: %1 agent name, %2 mode (container or native), %3 project folder.
            return qsTr("%1 started in %2 mode on %3").arg(a).arg(modeLabel(r.subject ? r.subject.mode : "")).arg(shortPath(r.subject ? r.subject.project : ""));
        case "session.end":
            //: %1 agent name, %2 duration, %3 exit code, %4 and %5 counts of connections.
            return qsTr("%1 finished after %2 (exit code %3); connections allowed: %4, refused: %5")
                .arg(a).arg(Fmt.duration(d.duration_s)).arg(v(d.exit_code)).arg(v(d.egress_allowed)).arg(v(d.egress_denied));
        case "egress.allow":
            return qsTr("%1 reached %2:%3").arg(a).arg(v(d.host)).arg(v(d.port));
        case "egress.deny":
            //: %4 is the technical reason, in English.
            return qsTr("%1 was stopped from reaching %2:%3 (%4)").arg(a).arg(v(d.host)).arg(v(d.port)).arg(v(d.reason));
        case "grant.request":
            return qsTr("Someone asked to give %1 more access: %2 %3").arg(a).arg(v(d.kind)).arg(v(d.value));
        case "grant.apply":
            return qsTr("%1 was given more access (%2 %3) after administrator approval").arg(a).arg(v(d.kind)).arg(v(d.value));
        case "relabel":
            return qsTr("%1 was handed %2 (%n file(s) labeled for its session)", "", Number(d.count || 0)).arg(a).arg(v(d.path));
        case "install":
            return qsTr("%1 tools were installed (%2 %3)").arg(a).arg(v(d.method)).arg(v(d.package));
        case "credential.use":
            return qsTr("%1 used the key %2 on %3 (the key stays in the session proxy; the agent never sees it)").arg(a).arg(v(d.credential)).arg(v(d.host));
        case "credential.strip":
            return qsTr("%1 sent credential headers (%2) to %3:%4; they were removed, keys go only to their own provider").arg(a).arg(v(d.headers)).arg(v(d.host)).arg(v(d.port));
        case "egress.session.start":
            return qsTr("Network for %1 is closed by default; %n name(s) allowed", "", (d.allow || []).length).arg(a);
        case "egress.session.end":
            return qsTr("Network rules for %1 were removed (%2)").arg(a).arg(v(d.reason));
        case "egress.grant":
            return qsTr("%1 may now also reach %2").arg(a).arg(v(d.entry));
        case "dns.allow":
            return qsTr("%1 looked up %2 (allowed, %3)").arg(a).arg(v(d.name)).arg(v(d.addresses));
        case "dns.deny":
            return qsTr("%1 asked for %2, which is not on its list; the lookup was refused").arg(a).arg(v(d.name));
        case "dns.rebinding":
            return qsTr("%1 pointed at a local address (%2); refused, to protect local services").arg(v(d.name)).arg(v(d.addresses));
        case "dns.direct":
            return qsTr("%1 tried to use another DNS server (%2); blocked").arg(a).arg(v(d.dst));
        case "egress.drop":
            return qsTr("%1 tried to connect straight to %2:%3 without an allowed name; dropped").arg(a).arg(v(d.dst)).arg(v(d.port));
        case "selinux.avc": {
            const sc = ("" + (d.scontext || "")).split(":");
            //: %1 program, %2 its SELinux domain, %3 permissions, %4 object class, %5 object name.
            return qsTr("SELinux stopped %1 (%2) from %3 on %4 %5").arg(v(d.comm)).arg(sc.length >= 3 ? sc[2] : v(d.scontext)).arg(v(d.perms)).arg(v(d.tclass)).arg(v(d.name));
        }
        case "selinux.error":
            return qsTr("SELinux reported a policy error: %1").arg(v(d.message));
        case "login.session":
            return qsTr("%1 logged in (session %2)").arg(v(d.user)).arg(v(d.login_session));
        case "auth.failure":
            return qsTr("A failed login or authentication for %1 (%2)").arg(v(d.acct)).arg(v(d.exe));
        case "polkit.auth":
            return o === "denied" ? qsTr("%1 failed to authenticate as an administrator for %2").arg(v(d.user)).arg(v(d.action))
                                  : qsTr("%1 authenticated as an administrator for %2").arg(v(d.user)).arg(v(d.action));
        case "escalation.pkexec":
            return o === "denied" ? qsTr("%1 tried to run %2 as %3 through pkexec and was refused (%4)").arg(v(d.user)).arg(v(d.command)).arg(v(d.as)).arg(v(d.reason))
                                  : qsTr("%1 ran %2 as %3 through pkexec").arg(v(d.user)).arg(v(d.command)).arg(v(d.as));
        case "escalation.sudo":
            return o === "denied" ? qsTr("%1 tried to run %2 as %3 with sudo and was refused (%4)").arg(v(d.user)).arg(v(d.command)).arg(v(d.as)).arg(v(d.reason))
                                  : qsTr("%1 ran %2 as %3 with sudo").arg(v(d.user)).arg(v(d.command)).arg(v(d.as));
        case "agent.grant.helper":
            return o === "ok" ? qsTr("The grant helper granted a request: %1").arg(v(d.text))
                              : qsTr("The grant helper refused a request: %1").arg(v(d.text));
        case "snapshot.create":
            return qsTr("Snapshot %1 was taken (%2)").arg(v(d.number)).arg(v(d.description));
        case "snapshot.rollback":
            return qsTr("The system was rolled back: snapshot %1 becomes the root at the next boot").arg(v(d.new_root));
        case "ledger.start":
            return qsTr("The activity record started (chain at record %1, exports signed with the %2 key %3)").arg(v(d.last_seq)).arg(keyKind(d.key_kind)).arg(v(d.key_id));
        case "ledger.seal":
            return qsTr("The record file was sealed and continues in a new file (%1)").arg(v(d.file));
        case "ledger.continue":
            return qsTr("The record continues from %1").arg(v(d.from));
        case "ledger.retention":
            return qsTr("%1 (records %2 to %3) was removed by the retention policy (%4)").arg(v(d.file)).arg(v(d.first_seq)).arg(v(d.last_seq)).arg(v(d.retention));
        case "ledger.refused":
            //: %1 is the refused operation as the program named it (delete, update), %2 the reason in English.
            return qsTr("A request to change the record was refused (%1: %2)").arg(v(d.op)).arg(v(d.reason));
        case "ledger.ratelimited":
            return qsTr("A program sent too many records; %n were refused", "", Number(d.dropped || 0));
        }
        return "";
    }

    // Text searched by the search field: what the person sees plus ids.
    function haystack(r) {
        const s = r.subject || {};
        return [sentence(r), r.text, r.event, r.producer, r.session, s.profile, s.project, s.app,
                whoLabel(who(r)), outcomeLabel(r.outcome), "#" + r.seq].join(" ").toLowerCase();
    }
}
