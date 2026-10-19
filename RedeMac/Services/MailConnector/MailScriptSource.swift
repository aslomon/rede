import Foundation

/// The one fixed script behind every Mail read. It is compiled once and entered only through
/// subroutine events whose parameters arrive as descriptors, so no Mail text is ever spliced into
/// source. Handlers only read: no send, no mark, no move, no activate, no UI scripting, and no
/// access to outgoing content, message source or attachments. `content of` appears in the bodies
/// handler alone; tests pin that.
///
/// Handler contract (all take one list of text arguments):
/// - viewerindex()                                  → {{viewerID, windowName, windowIndex}}
/// - viewerstate(viewerID, visibleLimit)            → {selectedCount, selectedRows, visibleCount, columns}
///     selectedRows: {id, messageID, subject, sender, replyTo, dateSent, mailbox}
///     columns: {ids, messageIDs, subjects, senders, datesSent}, parallel, at most visibleLimit long
/// - headersbatch(viewerID, poolLimit, id…)         → {{id, allHeaders}}
/// - bodiesbatch(viewerID, poolLimit, chars, id…)   → {{id, content}}
/// - outgoingmeta()                                 → {{id, subject, visible, {addresses}}}
///
/// Bulk reads over lists of message references (`id of vis`) fall back to a per-item loop under a
/// local deadline, because list-distributed property access is only proven by the first supervised
/// spike, as are compiling and running this text against Mail at all.
enum MailScriptSource {
  static let text = #"""
    on txt(v)
        if v is missing value then return ""
        try
            return v as text
        on error
            return ""
        end try
    end txt

    on cap(v, n)
        set s to my txt(v)
        if (count of s) > n then return text 1 thru n of s
        return s
    end cap

    on indexOf(wanted, ids)
        repeat with i from 1 to count of ids
            if (item i of ids) is wanted then return i
        end repeat
        return 0
    end indexOf

    on expired(stopAt)
        return (current date) > stopAt
    end expired

    on poolOf(v, poolLimit)
        tell application id "com.apple.mail"
            set vis to visible messages of v
            if (count of vis) > poolLimit then set vis to items 1 thru poolLimit of vis
            return vis & (selected messages of v)
        end tell
    end poolOf

    on idsOf(msgs, stopAt)
        tell application id "com.apple.mail"
            try
                return id of msgs
            on error
                set found to {}
                repeat with m in msgs
                    if my expired(stopAt) then exit repeat
                    try
                        set end of found to id of m
                    on error
                        set end of found to missing value
                    end try
                end repeat
                return found
            end try
        end tell
    end idsOf

    on columnsOf(msgs, stopAt)
        tell application id "com.apple.mail"
            try
                return {id of msgs, message id of msgs, subject of msgs, sender of msgs, date sent of msgs}
            on error
                set c1 to {}
                set c2 to {}
                set c3 to {}
                set c4 to {}
                set c5 to {}
                repeat with m in msgs
                    if my expired(stopAt) then exit repeat
                    try
                        set a1 to id of m
                        set a2 to ""
                        set a3 to ""
                        set a4 to ""
                        set a5 to missing value
                        try
                            set a2 to my txt(message id of m)
                        end try
                        try
                            set a3 to my txt(subject of m)
                        end try
                        try
                            set a4 to my txt(sender of m)
                        end try
                        try
                            set a5 to date sent of m
                        end try
                        set end of c1 to a1
                        set end of c2 to a2
                        set end of c3 to a3
                        set end of c4 to a4
                        set end of c5 to a5
                    end try
                end repeat
                return {c1, c2, c3, c4, c5}
            end try
        end tell
    end columnsOf

    on viewerindex(args)
        set outRows to {}
        with timeout of 2 seconds
            tell application id "com.apple.mail"
                set viewerCount to count of message viewers
                if viewerCount > 8 then set viewerCount to 8
                repeat with i from 1 to viewerCount
                    try
                        set v to message viewer i
                        set w to window of v
                        set end of outRows to {(id of v) as text, name of w, index of w}
                    end try
                end repeat
            end tell
        end timeout
        return outRows
    end viewerindex

    on viewerstate(args)
        set viewerID to (item 1 of args) as integer
        set visibleLimit to (item 2 of args) as integer
        set stopAt to (current date) + 4
        set selectedRows to {}
        set selectedCount to 0
        set visibleCount to 0
        set outColumns to {{}, {}, {}, {}, {}}
        with timeout of 2 seconds
            tell application id "com.apple.mail"
                set v to message viewer id viewerID
                set sel to selected messages of v
                set selectedCount to count of sel
                if selectedCount <= 3 then
                    repeat with i from 1 to selectedCount
                        set m to item i of sel
                        try
                            set mailboxName to ""
                            try
                                set mailboxName to name of mailbox of m
                            end try
                            set sentDate to missing value
                            try
                                set sentDate to date sent of m
                            end try
                            set end of selectedRows to {(id of m) as text, my txt(message id of m), my txt(subject of m), my txt(sender of m), my txt(reply to of m), sentDate, mailboxName}
                        end try
                    end repeat
                end if
                if visibleLimit > 0 then
                    set vis to visible messages of v
                    set visibleCount to count of vis
                    if visibleCount > visibleLimit then set vis to items 1 thru visibleLimit of vis
                    if (count of vis) > 0 then set outColumns to my columnsOf(vis, stopAt)
                end if
            end tell
        end timeout
        return {selectedCount, selectedRows, visibleCount, outColumns}
    end viewerstate

    on headersbatch(args)
        set viewerID to (item 1 of args) as integer
        set poolLimit to (item 2 of args) as integer
        set stopAt to (current date) + 4
        set outRows to {}
        with timeout of 2 seconds
            tell application id "com.apple.mail"
                set v to message viewer id viewerID
                set pool to my poolOf(v, poolLimit)
                set poolIDs to {}
                if (count of pool) > 0 then set poolIDs to my idsOf(pool, stopAt)
                repeat with k from 3 to count of args
                    if my expired(stopAt) then exit repeat
                    set idx to my indexOf((item k of args) as integer, poolIDs)
                    if idx > 0 then
                        try
                            set end of outRows to {(item k of args), my cap(all headers of (item idx of pool), 65536)}
                        end try
                    end if
                end repeat
            end tell
        end timeout
        return outRows
    end headersbatch

    on bodiesbatch(args)
        set viewerID to (item 1 of args) as integer
        set poolLimit to (item 2 of args) as integer
        set charLimit to (item 3 of args) as integer
        set stopAt to (current date) + 4
        set outRows to {}
        with timeout of 2 seconds
            tell application id "com.apple.mail"
                set v to message viewer id viewerID
                set pool to my poolOf(v, poolLimit)
                set poolIDs to {}
                if (count of pool) > 0 then set poolIDs to my idsOf(pool, stopAt)
                repeat with k from 4 to count of args
                    if my expired(stopAt) then exit repeat
                    set idx to my indexOf((item k of args) as integer, poolIDs)
                    if idx > 0 then
                        try
                            set end of outRows to {(item k of args), my cap(content of (item idx of pool), charLimit)}
                        end try
                    end if
                end repeat
            end tell
        end timeout
        return outRows
    end bodiesbatch

    on outgoingmeta(args)
        set outRows to {}
        with timeout of 2 seconds
            tell application id "com.apple.mail"
                set draftList to outgoing messages
                set draftCount to count of draftList
                if draftCount > 10 then set draftCount to 10
                repeat with i from 1 to draftCount
                    try
                        set o to item i of draftList
                        set addressList to {}
                        repeat with r in (to recipients of o)
                            set end of addressList to my txt(address of r)
                        end repeat
                        repeat with r in (cc recipients of o)
                            set end of addressList to my txt(address of r)
                        end repeat
                        set end of outRows to {(id of o) as text, my txt(subject of o), (visible of o), addressList}
                    end try
                end repeat
            end tell
        end timeout
        return outRows
    end outgoingmeta
    """#
}
