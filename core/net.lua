-- core/net.lua
-- Relay networking. Both players connect to the relay server.
-- Relay assigns lobby codes and forwards messages between clients.

local json = require("json")

WAR.NET.RELAY_HOST = "167.71.87.77"
WAR.NET.RELAY_PORT = 7777

local sock      = nil
local recv_buf  = ""
WAR.NET._expected_seq = nil   -- next expected _seq from server; nil = first message

function WAR.NET.connect()
    if sock then return true end
    local socket = require("socket")
    local s = socket.tcp()
    s:settimeout(8)
    local port = WAR.beta_test == 1 and 7778 or WAR.NET.RELAY_PORT
    local ok, err = s:connect(WAR.NET.RELAY_HOST, port)
    if not ok then s:close(); return false, err end
    s:settimeout(0)
    -- Ask the OS to send keepalive probes on idle connections.
    -- This catches dead sockets that TCP itself wouldn't detect for minutes.
    pcall(function() s:setoption("keepalive", true) end)
    sock = s
    WAR.NET.sock = sock
    recv_buf = ""
    WAR.NET._expected_seq = nil
    WAR.log(string.format("[WAR NET] connected to relay %s:%d", WAR.NET.RELAY_HOST, port))
    return true
end

function WAR.NET.disconnect()
    if sock then
        pcall(function() sock:close() end)
        sock = nil
        WAR.NET.sock = nil
        recv_buf = ""
        WAR.NET._expected_seq = nil
    end
end

function WAR.NET.connected()
    return sock ~= nil
end

function WAR.NET.send(msg)
    if not sock then return end
    local ok_enc, encoded = pcall(json.encode, msg)
    if not ok_enc then
        WAR.log("[WAR NET] json.encode failed: " .. tostring(encoded))
        return
    end
    local ok, err = sock:send(encoded .. "\n")
    if not ok then WAR.log("[WAR NET] send err: " .. tostring(err)) end
end

-- Achievement plumbing. Call sites name the achievement key and nothing else,
-- so the wire shape lives in one place per direction.
function WAR.NET.claim_achievement(key)
    if not key then return end
    WAR.NET.send({ action = "claimAchievement", key = key })
end

function WAR.NET.increment_achievement(key, count)
    if not key or not count or count <= 0 then return end
    WAR.NET.send({ action = "incrementAchievement", key = key, count = count })
end

-- Proactive keepalive: send a pong every ~8 seconds regardless of whether the
-- relay asked for one. Any message reaching the relay clears its _waiting_pong
-- flag, so a brief stall that delays a real pong response won't kill the
-- connection as long as the client was recently sending anything at all.
local _keepalive_last = 0
local KEEPALIVE_INTERVAL = 8

function WAR.NET.keepalive()
    if not sock then return end
    local now = (love and love.timer and love.timer.getTime()) or 0
    if now - _keepalive_last < KEEPALIVE_INTERVAL then return end
    _keepalive_last = now
    WAR.NET.send({ action = "pong" })
end

function WAR.NET.poll()
    if not sock then return {} end
    -- receive(4096) with timeout=0 returns nil,"timeout",partial when < 4096 bytes
    -- available. Accumulate the partial too, not just the "full" chunk.
    local chunk, err, partial = sock:receive(4096)
    if chunk then
        recv_buf = recv_buf .. chunk
    elseif partial and #partial > 0 then
        recv_buf = recv_buf .. partial
    elseif err == "closed" then
        WAR.log("[WAR NET] relay disconnected")
        WAR.NET.disconnect()
        WAR.NET.on_relay_disconnected()
        return {}
    end

    local msgs = {}
    while true do
        local line, rest = recv_buf:match("^([^\n]+)\n(.*)")
        if not line then break end
        recv_buf = rest
        local ok, decoded = pcall(json.decode, line)
        if ok and decoded then
            -- Track sequence numbers from server to detect relay bugs.
            local seq = decoded._seq
            if seq ~= nil then
                if WAR.NET._expected_seq ~= nil and seq ~= WAR.NET._expected_seq then
                    WAR.log("[WAR NET] seq gap: expected " .. WAR.NET._expected_seq
                          .. " got " .. seq)
                end
                WAR.NET._expected_seq = seq + 1
            end

            -- Respond to heartbeat pings here, before they reach game logic.
            if decoded.action == "ping" then
                WAR.NET.send({action = "pong"})
            else
                msgs[#msgs+1] = decoded
            end
        end
    end
    return msgs
end

function WAR.NET.on_relay_disconnected() end

WAR.log("[WAR] net loaded")
