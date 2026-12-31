import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { corsHeaders } from "../_shared/cors.ts";
import {
  getSupabaseAdmin,
  getSupabaseClient,
  verifyAuth,
  verifyCronOrServiceSecret,
} from "../_shared/supabase.ts";
import {
  getFcmAccessToken,
  sendFCMMessageDetailed,
  sendToTopic,
} from "../_shared/fcm.ts";

type PushEventType =
  | "MESSAGE_NEW"
  | "MESSAGE_DELETED"
  | "READ_HISTORY"
  | "MESSAGE_MUTED"
  | "SESSION_REVOKE"
  | "PHONE_CALL_REQUEST"
  | "PHONE_CALL_CANCEL"
  | "PHONE_CALL_ANSWERED_ELSEWHERE"
  | "GAME_INVITE"
  | "MESSAGE_ANNOUNCEMENT";

interface PushDeviceRow {
  user_id: string;
  token: string;
}

interface OutboundDispatchItem {
  userId: string;
  silent: boolean;
  dataOnlyAndroid?: boolean;
  title?: string;
  body?: string;
  ttl?: string;
  tag?: string;
  threadId?: string;
  channelId?: string;
  data: Record<string, string>;
}

const USER_CHUNK_SIZE = 500;
const DEVICE_PAGE_SIZE = 1000;
const FCM_BATCH_CONCURRENCY = 50;
const PRUNE_CHUNK_SIZE = 200;

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function hasCronOrServiceAuth(req: Request): boolean {
  try {
    verifyCronOrServiceSecret(req);
    return true;
  } catch {
    return false;
  }
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function optStr(value: unknown): string | undefined {
  if (typeof value === "string") {
    const trimmed = value.trim();
    return trimmed.length > 0 ? trimmed : undefined;
  }
  if (typeof value === "number" || typeof value === "boolean") {
    return String(value);
  }
  return undefined;
}

function parseBool(value: unknown): boolean | undefined {
  if (typeof value === "boolean") {
    return value;
  }
  if (typeof value === "number") {
    if (value === 1) return true;
    if (value === 0) return false;
    return undefined;
  }
  if (typeof value === "string") {
    const normalized = value.trim().toLowerCase();
    if (normalized === "true" || normalized === "1") return true;
    if (normalized === "false" || normalized === "0") return false;
  }
  return undefined;
}

function coerceFcmData(input: Record<string, unknown>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(input)) {
    if (v === undefined || v === null) continue;
    out[k] = typeof v === "string" ? v : String(v);
  }
  return out;
}

function formatMessagePreview(textValue: unknown, msgTypeValue: unknown): string {
  const text = optStr(textValue);
  if (text) {
    return text.length > 160 ? `${text.slice(0, 157)}...` : text;
  }
  const msgType = optStr(msgTypeValue)?.toLowerCase();
  switch (msgType) {
    case "image":
      return "📷 Photo";
    case "video":
      return "🎥 Video";
    case "voicenote":
    case "voice":
    case "audio":
      return "🎤 Voice note";
    case "poll":
      return "📊 Poll";
    case "file":
    case "document":
      return "📎 Attachment";
    default:
      return "Sent a message";
  }
}

function buildFcmTokenPayload(token: string, item: OutboundDispatchItem) {
  if (item.silent) {
    return {
      message: {
        token,
        data: coerceFcmData({ ...item.data, silent: "true" }),
        android: {
          priority: "high",
          ...(item.ttl ? { ttl: item.ttl } : {}),
        },
        apns: {
          headers: {
            "apns-push-type": "background",
            "apns-priority": "5",
          },
          payload: {
            aps: {
              "content-available": 1,
            },
          },
        },
      },
    };
  }

  if (item.dataOnlyAndroid) {
    // Data-only on Android (no top-level notification block) so FirebaseMessagingService
    // always invokes our background handler / TelecomManager full-screen call stack even when terminated.
    return {
      message: {
        token,
        data: coerceFcmData(item.data),
        android: {
          priority: "high",
          ...(item.ttl ? { ttl: item.ttl } : {}),
        },
        apns: {
          headers: {
            "apns-priority": "10",
          },
          payload: {
            aps: {
              alert: {
                title: item.title ?? "",
                body: item.body ?? "",
              },
              sound: "default",
              "mutable-content": 1,
              "content-available": 1,
              ...(item.threadId ? { "thread-id": item.threadId } : {}),
            },
          },
        },
      },
    };
  }

  return {
    message: {
      token,
      notification: {
        title: item.title ?? "",
        body: item.body ?? "",
      },
      data: coerceFcmData(item.data),
      android: {
        priority: "high",
        ...(item.ttl ? { ttl: item.ttl } : {}),
        notification: {
          channel_id: item.channelId ?? "quest_chat",
          sound: "default",
          ...(item.tag ? { tag: item.tag } : {}),
        },
      },
      apns: {
        headers: {
          "apns-priority": "10",
        },
        payload: {
          aps: {
            sound: "default",
            "mutable-content": 1,
            ...(item.threadId ? { "thread-id": item.threadId } : {}),
          },
        },
      },
    },
  };
}

function buildFcmTopicPayload(
  topic: string,
  title: string,
  body: string,
  data: Record<string, string>,
  channelId = "quest_chat",
  threadId?: string
) {
  return {
    message: {
      topic,
      notification: { title, body },
      data: coerceFcmData(data),
      android: {
        priority: "high",
        notification: {
          channel_id: channelId,
          sound: "default",
        },
      },
      apns: {
        headers: {
          "apns-priority": "10",
        },
        payload: {
          aps: {
            sound: "default",
            "mutable-content": 1,
            ...(threadId ? { "thread-id": threadId } : {}),
          },
        },
      },
    },
  };
}

async function fetchActiveDevicesForUsers(
  admin: ReturnType<typeof getSupabaseAdmin>,
  userIds: string[]
): Promise<Map<string, string[]>> {
  const uniqueUserIds = Array.from(new Set(userIds.filter((id) => id.length > 0)));
  const tokenMap = new Map<string, string[]>();

  for (let i = 0; i < uniqueUserIds.length; i += USER_CHUNK_SIZE) {
    const chunk = uniqueUserIds.slice(i, i + USER_CHUNK_SIZE);
    const { data, error } = await admin
      .from("user_push_devices")
      .select("user_id, token")
      .in("user_id", chunk)
      .eq("is_active", true)
      .eq("token_type", "fcm");

    if (error) {
      throw new Error(`Failed querying user_push_devices: ${error.message}`);
    }

    for (const row of (data ?? []) as PushDeviceRow[]) {
      if (!row.user_id || !row.token) continue;
      const existing = tokenMap.get(row.user_id) ?? [];
      existing.push(row.token);
      tokenMap.set(row.user_id, existing);
    }
  }

  return tokenMap;
}

async function fetchAllActiveFcmDevices(
  admin: ReturnType<typeof getSupabaseAdmin>
): Promise<PushDeviceRow[]> {
  const devices: PushDeviceRow[] = [];
  let offset = 0;

  while (true) {
    const { data, error } = await admin
      .from("user_push_devices")
      .select("user_id, token")
      .eq("is_active", true)
      .eq("token_type", "fcm")
      .order("created_at", { ascending: true })
      .order("id", { ascending: true })
      .range(offset, offset + DEVICE_PAGE_SIZE - 1);

    if (error) {
      throw new Error(`Failed paginating user_push_devices: ${error.message}`);
    }

    const batch = (data ?? []) as PushDeviceRow[];
    for (const row of batch) {
      if (row.user_id && row.token) {
        devices.push(row);
      }
    }

    if (batch.length < DEVICE_PAGE_SIZE) {
      break;
    }
    offset += DEVICE_PAGE_SIZE;
  }

  return devices;
}

async function pruneUnregisteredTokens(
  admin: ReturnType<typeof getSupabaseAdmin>,
  tokens: string[]
): Promise<number> {
  const uniqueTokens = Array.from(new Set(tokens.filter((t) => t.length > 0)));
  if (uniqueTokens.length === 0) return 0;

  let pruned = 0;
  for (let i = 0; i < uniqueTokens.length; i += PRUNE_CHUNK_SIZE) {
    const chunk = uniqueTokens.slice(i, i + PRUNE_CHUNK_SIZE);
    const { error } = await admin
      .from("user_push_devices")
      .update({ is_active: false })
      .eq("token_type", "fcm")
      .in("token", chunk);

    if (error) {
      console.error("Failed pruning unregistered push tokens:", error.message);
    } else {
      pruned += chunk.length;
    }
  }
  return pruned;
}

async function dispatchItemsToDevices(
  admin: ReturnType<typeof getSupabaseAdmin>,
  items: OutboundDispatchItem[],
  preloadedDevices?: PushDeviceRow[]
): Promise<{ attempted: number; sent: number; failed: number; pruned: number }> {
  if (items.length === 0 && (!preloadedDevices || preloadedDevices.length === 0)) {
    return { attempted: 0, sent: 0, failed: 0, pruned: 0 };
  }

  const sendJobs: Array<{ token: string; payload: unknown }> = [];

  if (preloadedDevices && items.length === 1) {
    const template = items[0];
    for (const device of preloadedDevices) {
      const itemForUser: OutboundDispatchItem = {
        ...template,
        userId: device.user_id,
        data: {
          ...template.data,
          userId: device.user_id,
        },
      };
      sendJobs.push({
        token: device.token,
        payload: buildFcmTokenPayload(device.token, itemForUser),
      });
    }
  } else {
    const tokenMap = await fetchActiveDevicesForUsers(
      admin,
      items.map((item) => item.userId)
    );

    for (const item of items) {
      const tokens = tokenMap.get(item.userId) ?? [];
      for (const token of tokens) {
        sendJobs.push({
          token,
          payload: buildFcmTokenPayload(token, item),
        });
      }
    }
  }

  if (sendJobs.length === 0) {
    return { attempted: 0, sent: 0, failed: 0, pruned: 0 };
  }

  const { accessToken, projectId } = await getFcmAccessToken();

  let sent = 0;
  let failed = 0;
  const unregisteredTokens: string[] = [];

  for (let i = 0; i < sendJobs.length; i += FCM_BATCH_CONCURRENCY) {
    const batch = sendJobs.slice(i, i + FCM_BATCH_CONCURRENCY);
    const results = await Promise.all(
      batch.map(async (job) => {
        const res = await sendFCMMessageDetailed(
          job.payload,
          accessToken,
          projectId
        );
        return { token: job.token, res };
      })
    );

    for (const { token, res } of results) {
      if (res.ok) {
        sent += 1;
      } else {
        failed += 1;
        if (res.unregistered) {
          unregisteredTokens.push(token);
        } else {
          console.error(
            `FCM dispatch failed [${res.status}] (${res.errorCode ?? "UNKNOWN"}):`,
            res.rawBody ?? ""
          );
        }
      }
    }
  }

  const pruned = await pruneUnregisteredTokens(admin, unregisteredTokens);
  return {
    attempted: sendJobs.length,
    sent,
    failed,
    pruned,
  };
}

async function resolveProfileName(
  admin: ReturnType<typeof getSupabaseAdmin>,
  userId: string
): Promise<string> {
  const { data } = await admin
    .from("profiles")
    .select("id, name, username")
    .eq("id", userId)
    .maybeSingle();

  return optStr(data?.name) ?? optStr(data?.username) ?? "Someone";
}

async function handleMessageNew(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>
): Promise<Response> {
  const roomId = optStr(rec.roomId ?? rec.room_id);
  const senderId = optStr(rec.senderId ?? rec.sender_id);
  const messageId = optStr(rec.id ?? rec.messageId);

  if (!roomId || !senderId) {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "missing_room_or_sender",
    });
  }

  const explicitUserId = optStr(rec.userId ?? rec.user_id);
  let recipientIds: string[] = [];

  if (explicitUserId && explicitUserId !== senderId) {
    recipientIds = [explicitUserId];
  } else {
    const { data: participants, error: partErr } = await admin
      .from("chat_participants")
      .select("userId, is_muted")
      .eq("roomId", roomId)
      .neq("userId", senderId);

    if (partErr) {
      throw new Error(`Failed querying chat_participants: ${partErr.message}`);
    }

    recipientIds = Array.from(
      new Set(
        (participants ?? [])
          .filter((p) => p.is_muted !== true)
          .map((p) => optStr(p.userId))
          .filter((id): id is string => Boolean(id))
      )
    );
  }

  if (recipientIds.length === 0) {
    return jsonResponse({
      ok: true,
      eventType: "MESSAGE_NEW",
      attempted: 0,
      sent: 0,
      failed: 0,
      pruned: 0,
    });
  }

  const [senderName, roomRes] = await Promise.all([
    resolveProfileName(admin, senderId),
    admin
      .from("chat_rooms")
      .select("id, name, isGroup, room_type")
      .eq("id", roomId)
      .maybeSingle(),
  ]);

  const room = roomRes.data;
  const isGroupOrChannel =
    room?.isGroup === true ||
    room?.room_type === "group" ||
    room?.room_type === "channel";

  const recMeta = isPlainObject(rec.metadata) ? rec.metadata : {};
  if (recMeta.is_silent === true) {
    return jsonResponse({
      ok: true,
      eventType: "MESSAGE_NEW",
      skipped: true,
      reason: "silent_message",
    });
  }

  const msgTypeStr = optStr(rec.type ?? rec.messageType) ?? "text";
  let messagePreview: string;
  if (recMeta.is_view_once === true) {
    messagePreview = msgTypeStr === "video" ? "🎥 View Once video" : "📷 View Once photo";
  } else if (recMeta.is_spoiler === true) {
    messagePreview = msgTypeStr === "video" ? "🎥 Spoiler video" : "📷 Spoiler photo";
  } else if (msgTypeStr === "roundVideo") {
    messagePreview = "🎥 Video message";
  } else if (msgTypeStr === "location") {
    messagePreview = "📍 Shared a location";
  } else if (msgTypeStr === "profileCard") {
    messagePreview = "👤 Shared a profile";
  } else {
    messagePreview = formatMessagePreview(
      rec.text ?? rec.messagePreview,
      msgTypeStr
    );
  }
  const title = isGroupOrChannel ? (optStr(room?.name) ?? senderName) : senderName;
  const body = isGroupOrChannel
    ? `${senderName}: ${messagePreview}`
    : messagePreview;
  const route = `/connect/${roomId}`;

  const items: OutboundDispatchItem[] = recipientIds.map((recipientId) => ({
    userId: recipientId,
    silent: false,
    title,
    body,
    channelId: "quest_chat",
    tag: `room_${roomId}`,
    threadId: roomId,
    data: {
      type: "MESSAGE_NEW",
      userId: recipientId,
      roomId,
      senderId,
      senderName,
      ...(messageId ? { messageId } : {}),
      messagePreview,
      title,
      body,
      route,
    },
  }));

  const stats = await dispatchItemsToDevices(admin, items);
  return jsonResponse({
    ok: true,
    eventType: "MESSAGE_NEW",
    ...stats,
  });
}

async function handleMessageDeleted(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>
): Promise<Response> {
  const roomId = optStr(rec.roomId ?? rec.room_id);
  const messageId = optStr(rec.id ?? rec.messageId);

  if (!roomId || !messageId) {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "missing_room_or_message_id",
    });
  }

  const explicitUserId = optStr(rec.userId ?? rec.user_id);
  let recipientIds: string[] = [];

  if (explicitUserId) {
    recipientIds = [explicitUserId];
  } else {
    const { data: participants, error: partErr } = await admin
      .from("chat_participants")
      .select("userId")
      .eq("roomId", roomId);

    if (partErr) {
      throw new Error(`Failed querying chat_participants: ${partErr.message}`);
    }

    recipientIds = Array.from(
      new Set(
        (participants ?? [])
          .map((p) => optStr(p.userId))
          .filter((id): id is string => Boolean(id))
      )
    );
  }

  if (recipientIds.length === 0) {
    return jsonResponse({
      ok: true,
      eventType: "MESSAGE_DELETED",
      attempted: 0,
      sent: 0,
      failed: 0,
      pruned: 0,
    });
  }

  const route = `/connect/${roomId}`;
  const items: OutboundDispatchItem[] = recipientIds.map((recipientId) => ({
    userId: recipientId,
    silent: true,
    data: {
      type: "MESSAGE_DELETED",
      userId: recipientId,
      roomId,
      messageId,
      silent: "true",
      route,
    },
  }));

  const stats = await dispatchItemsToDevices(admin, items);
  return jsonResponse({
    ok: true,
    eventType: "MESSAGE_DELETED",
    ...stats,
  });
}

async function handleParticipantUpdate(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>,
  oldRec: Record<string, unknown> | null,
  forcedEvent?: "READ_HISTORY" | "MESSAGE_MUTED"
): Promise<Response> {
  const userId = optStr(rec.userId ?? rec.user_id);
  const roomId = optStr(rec.roomId ?? rec.room_id);

  if (!userId || !roomId) {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "missing_user_or_room_id",
    });
  }

  const route = `/connect/${roomId}`;
  const items: OutboundDispatchItem[] = [];
  const emittedEvents: PushEventType[] = [];

  const isUnreadZero = rec.unread_count === 0 || rec.unread_count === "0";
  const unreadDroppedToZero =
    forcedEvent === "READ_HISTORY" ||
    (forcedEvent === undefined &&
      isUnreadZero &&
      (oldRec === null ||
        oldRec.unread_count !== 0 ||
        (oldRec.lastReadAt !== undefined &&
          oldRec.lastReadAt !== rec.lastReadAt)));

  const newMuted = parseBool(rec.is_muted) ?? parseBool(rec.isMuted);
  const oldMuted =
    oldRec !== null
      ? (parseBool(oldRec.is_muted) ?? parseBool(oldRec.isMuted))
      : undefined;

  const muteChanged =
    forcedEvent === "MESSAGE_MUTED" ||
    (forcedEvent === undefined &&
      oldMuted !== undefined &&
      newMuted !== undefined &&
      newMuted !== oldMuted);

  if (unreadDroppedToZero) {
    emittedEvents.push("READ_HISTORY");
    items.push({
      userId,
      silent: true,
      data: {
        type: "READ_HISTORY",
        userId,
        roomId,
        silent: "true",
        route,
      },
    });
  }

  if (muteChanged) {
    emittedEvents.push("MESSAGE_MUTED");
    const isMutedVal = parseBool(rec.isMuted) ?? parseBool(rec.is_muted) ?? false;
    items.push({
      userId,
      silent: true,
      data: {
        type: "MESSAGE_MUTED",
        userId,
        roomId,
        isMuted: String(isMutedVal),
        silent: "true",
        route,
      },
    });
  }

  if (items.length === 0) {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "no_push_trigger",
    });
  }

  const stats = await dispatchItemsToDevices(admin, items);
  return jsonResponse({
    ok: true,
    eventType: emittedEvents.length === 1 ? emittedEvents[0] : emittedEvents,
    ...stats,
  });
}

async function handlePhoneCallRequest(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>,
  enforceRingingStatus: boolean
): Promise<Response> {
  if (enforceRingingStatus && rec.status !== "ringing") {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "call_not_ringing",
    });
  }

  const callId = optStr(rec.id ?? rec.callId);
  const callerId = optStr(rec.caller_id ?? rec.callerId ?? rec.senderId);
  const calleeId = optStr(rec.callee_id ?? rec.calleeId ?? rec.userId);
  const callType =
    (rec.call_type ?? rec.callType) === "video" ? "video" : "audio";
  const roomId = optStr(rec.room_id ?? rec.roomId);

  if (!callId || !callerId || !calleeId) {
    return jsonResponse({
      ok: true,
      skipped: true,
      reason: "missing_call_fields",
    });
  }

  const [callerName, callerProfileRes] = await Promise.all([
    resolveProfileName(admin, callerId),
    admin
      .from("profiles")
      .select("avatar_url")
      .eq("id", callerId)
      .maybeSingle(),
  ]);
  const callerAvatarUrl = optStr(callerProfileRes.data?.avatar_url);
  const title = callerName;
  const body =
    callType === "video" ? "Incoming video call" : "Incoming voice call";
  const route = `/call/${callId}?action=incoming`;

  const item: OutboundDispatchItem = {
    userId: calleeId,
    silent: false,
    dataOnlyAndroid: true,
    title,
    body,
    ttl: "45s",
    channelId: "quest_calls",
    tag: `call_${callId}`,
    threadId: roomId ?? callId,
    data: {
      type: "PHONE_CALL_REQUEST",
      userId: calleeId,
      callId,
      callType,
      senderId: callerId,
      senderName: callerName,
      ...(callerAvatarUrl ? { senderAvatarUrl: callerAvatarUrl } : {}),
      ...(roomId ? { roomId } : {}),
      title,
      body,
      route,
    },
  };

  const stats = await dispatchItemsToDevices(admin, [item]);
  return jsonResponse({
    ok: true,
    eventType: "PHONE_CALL_REQUEST",
    ...stats,
  });
}

async function handlePhoneCallUpdate(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>,
  oldRec: Record<string, unknown> | null
): Promise<Response> {
  const prevStatus = optStr(oldRec?.status);
  const nextStatus = optStr(rec.status);
  const callId = optStr(rec.id ?? rec.callId);
  const calleeId = optStr(rec.callee_id ?? rec.calleeId);
  const roomId = optStr(rec.room_id ?? rec.roomId);

  if (!callId || !calleeId || !nextStatus) {
    return jsonResponse({ ok: true, skipped: true, reason: "missing_call_update_fields" });
  }
  if (prevStatus && prevStatus !== "ringing") {
    return jsonResponse({ ok: true, skipped: true, reason: "previous_status_not_ringing" });
  }

  const eventType: PushEventType | null =
    nextStatus === "accepted"
      ? "PHONE_CALL_ANSWERED_ELSEWHERE"
      : nextStatus === "ended" || nextStatus === "missed" || nextStatus === "declined"
      ? "PHONE_CALL_CANCEL"
      : null;

  if (!eventType) {
    return jsonResponse({ ok: true, skipped: true, reason: `ignored_call_status:${nextStatus}` });
  }

  const item: OutboundDispatchItem = {
    userId: calleeId,
    silent: true,
    ttl: "30s",
    channelId: "quest_calls",
    tag: `call_${callId}`,
    threadId: roomId ?? callId,
    data: {
      type: eventType,
      userId: calleeId,
      callId,
      status: nextStatus,
      ...(roomId ? { roomId } : {}),
    },
  };

  const stats = await dispatchItemsToDevices(admin, [item]);
  return jsonResponse({
    ok: true,
    eventType,
    ...stats,
  });
}

async function handleGameInvite(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rec: Record<string, unknown>,
  oldRec: Record<string, unknown> | null,
  operation: string
): Promise<Response> {
  const inviteId = optStr(rec.id);
  const senderId = optStr(rec.sender_id);
  const recipientId = optStr(rec.recipient_id);
  const roomId = optStr(rec.room_id);
  const gameSlug = optStr(rec.game_slug);
  const sessionId = optStr(rec.session_id);
  const status = optStr(rec.status);
  const gameTitle = gameSlug === "truth-or-dare" ? "Truth or Dare" : "Tic-Tac-Toe";

  if (!inviteId || !senderId || !recipientId || !roomId) {
    return jsonResponse({ ok: true, skipped: true, reason: "missing_invite_fields" });
  }

  let userId: string;
  let title: string;
  let body: string;
  let route: string;
  let actorId: string;
  let actorName: string;

  if (operation === "INSERT" && status === "pending") {
    const expiresAt = Date.parse(optStr(rec.expires_at) ?? "");
    if (Number.isFinite(expiresAt) && expiresAt <= Date.now()) {
      return jsonResponse({ ok: true, skipped: true, reason: "invite_expired" });
    }
    userId = recipientId;
    actorId = senderId;
    actorName = await resolveProfileName(admin, senderId);
    title = "Game invite";
    body = `${actorName} invited you to play ${gameTitle}`;
    route = `/connect/${roomId}`;
  } else if (
    operation === "UPDATE" &&
    oldRec?.status === "pending" &&
    status === "accepted" &&
    sessionId &&
    (gameSlug === "tictactoe" || gameSlug === "truth-or-dare")
  ) {
    userId = senderId;
    actorId = recipientId;
    actorName = await resolveProfileName(admin, recipientId);
    title = "Invite accepted";
    body = `${actorName} is ready to play ${gameTitle}`;
    route = `/explore/games/${gameSlug}?session=${sessionId}&role=X&peerUid=${recipientId}&inviteId=${inviteId}`;
  } else {
    return jsonResponse({ ok: true, skipped: true, reason: "invite_state_not_pushable" });
  }

  const item: OutboundDispatchItem = {
    userId,
    silent: false,
    title,
    body,
    channelId: "quest_general",
    tag: `game_invite_${inviteId}`,
    threadId: roomId,
    data: {
      type: "GAME_INVITE",
      userId,
      senderId: actorId,
      senderName: actorName,
      roomId,
      title,
      body,
      route,
    },
  };
  const stats = await dispatchItemsToDevices(admin, [item]);
  return jsonResponse({ ok: true, eventType: "GAME_INVITE", ...stats });
}

async function handleAnnouncement(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rawBody: Record<string, unknown>
): Promise<Response> {
  const title = optStr(rawBody.title);
  const body = optStr(rawBody.body);

  if (!title || !body) {
    return jsonResponse(
      { error: "title and body are required for MESSAGE_ANNOUNCEMENT" },
      400
    );
  }

  const announcementId = optStr(rawBody.announcementId) ?? crypto.randomUUID();
  const roomId = optStr(rawBody.roomId);
  const route =
    optStr(rawBody.route) ?? (roomId ? `/connect/${roomId}` : "/notifications");
  const topic = optStr(rawBody.topic);

  if (rawBody.useTopic === true && topic) {
    const { accessToken, projectId } = await getFcmAccessToken();
    const topicPayload = buildFcmTopicPayload(
      topic,
      title,
      body,
      {
        type: "MESSAGE_ANNOUNCEMENT",
        announcementId,
        title,
        body,
        ...(roomId ? { roomId } : {}),
        route,
      },
      "quest_chat",
      roomId ?? announcementId
    );
    const ok = await sendToTopic(topicPayload, accessToken, projectId);
    return jsonResponse({
      ok,
      eventType: "MESSAGE_ANNOUNCEMENT",
      mode: "topic",
      topic,
      announcementId,
      attempted: 1,
      sent: ok ? 1 : 0,
      failed: ok ? 0 : 1,
      pruned: 0,
    });
  }

  const hasTargetUserIdsField =
    rawBody.targetUserIds !== undefined && rawBody.targetUserIds !== null;

  if (hasTargetUserIdsField && !Array.isArray(rawBody.targetUserIds)) {
    return jsonResponse(
      { error: "targetUserIds must be an array of user IDs" },
      400
    );
  }

  let devices: PushDeviceRow[] = [];
  if (Array.isArray(rawBody.targetUserIds)) {
    const rawTargetUserIds = rawBody.targetUserIds
      .map((id) => optStr(id))
      .filter((id): id is string => Boolean(id));

    if (rawTargetUserIds.length === 0) {
      return jsonResponse({
        ok: true,
        eventType: "MESSAGE_ANNOUNCEMENT",
        announcementId,
        attempted: 0,
        sent: 0,
        failed: 0,
        pruned: 0,
      });
    }

    const tokenMap = await fetchActiveDevicesForUsers(admin, rawTargetUserIds);
    for (const [userId, tokens] of tokenMap.entries()) {
      for (const token of tokens) {
        devices.push({ user_id: userId, token });
      }
    }
  } else {
    devices = await fetchAllActiveFcmDevices(admin);
  }

  const templateItem: OutboundDispatchItem = {
    userId: "",
    silent: false,
    title,
    body,
    channelId: "quest_chat",
    tag: `announcement_${announcementId}`,
    threadId: roomId ?? announcementId,
    data: {
      type: "MESSAGE_ANNOUNCEMENT",
      userId: "",
      announcementId,
      title,
      body,
      ...(roomId ? { roomId } : {}),
      route,
    },
  };

  const stats = await dispatchItemsToDevices(admin, [templateItem], devices);
  return jsonResponse({
    ok: true,
    eventType: "MESSAGE_ANNOUNCEMENT",
    announcementId,
    ...stats,
  });
}

async function handleSessionRevoke(
  admin: ReturnType<typeof getSupabaseAdmin>,
  rawBody: Record<string, unknown>
): Promise<Response> {
  const userId = optStr(rawBody.userId ?? rawBody.user_id);
  if (!userId) {
    return jsonResponse(
      { error: "userId is required for SESSION_REVOKE" },
      400
    );
  }

  const reason = optStr(rawBody.reason ?? rawBody.messagePreview);
  const item: OutboundDispatchItem = {
    userId,
    silent: true,
    data: {
      type: "SESSION_REVOKE",
      userId,
      silent: "true",
      ...(reason ? { messagePreview: reason } : {}),
    },
  };

  const stats = await dispatchItemsToDevices(admin, [item]);
  return jsonResponse({
    ok: true,
    eventType: "SESSION_REVOKE",
    ...stats,
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method Not Allowed" }, 405);
  }

  try {
    const isServiceCall = hasCronOrServiceAuth(req);
    const admin = getSupabaseAdmin();

    let authenticatedUser: { id: string; is_anonymous?: boolean } | null = null;
    if (!isServiceCall) {
      try {
        authenticatedUser = await verifyAuth(req, getSupabaseClient(req));
      } catch (authErr) {
        return jsonResponse(
          {
            error:
              authErr instanceof Error ? authErr.message : "Unauthorized",
          },
          401
        );
      }

      if (authenticatedUser?.is_anonymous === true) {
        return jsonResponse(
          { error: "Forbidden: Anonymous sessions cannot dispatch pushes" },
          403
        );
      }
    }

    let rawBody: unknown;
    try {
      rawBody = await req.json();
    } catch {
      return jsonResponse({ error: "Invalid JSON payload" }, 400);
    }

    if (!isPlainObject(rawBody)) {
      return jsonResponse({ error: "Payload must be a JSON object" }, 400);
    }

    if (!isServiceCall) {
      if (rawBody.type !== "MESSAGE_ANNOUNCEMENT") {
        return jsonResponse(
          { error: "Forbidden: Admin announcement access only" },
          403
        );
      }

      const { data: profile, error: profileErr } = await admin
        .from("profiles")
        .select("role")
        .eq("id", authenticatedUser!.id)
        .maybeSingle();

      if (profileErr || profile?.role !== "admin") {
        return jsonResponse(
          { error: "Forbidden: Admin role required" },
          403
        );
      }
    }

    // 1. Direct announcement invocation (admin JWT or service/cron)
    if (rawBody.type === "MESSAGE_ANNOUNCEMENT") {
      return await handleAnnouncement(admin, rawBody);
    }

    // 2. Direct session revoke (service/cron only)
    if (rawBody.type === "SESSION_REVOKE") {
      return await handleSessionRevoke(admin, rawBody);
    }

    // 3. Database Webhook envelopes
    const table = optStr(rawBody.table);
    const webhookOp = optStr(rawBody.type);

    if (table && (webhookOp === "INSERT" || webhookOp === "UPDATE" || webhookOp === "DELETE")) {
      const record = isPlainObject(rawBody.record) ? rawBody.record : null;
      const oldRecord = isPlainObject(rawBody.old_record)
        ? rawBody.old_record
        : null;

      if (table === "chat_messages" && webhookOp === "INSERT" && record) {
        return await handleMessageNew(admin, record);
      }

      if (table === "chat_messages" && webhookOp === "DELETE") {
        const target = oldRecord ?? record;
        if (!target) {
          return jsonResponse({
            ok: true,
            skipped: true,
            reason: "missing_deleted_record",
          });
        }
        return await handleMessageDeleted(admin, target);
      }

      if (table === "chat_participants" && webhookOp === "UPDATE" && record) {
        return await handleParticipantUpdate(admin, record, oldRecord);
      }

      if (table === "call_sessions" && webhookOp === "INSERT" && record) {
        return await handlePhoneCallRequest(admin, record, true);
      }

      if (table === "call_sessions" && webhookOp === "UPDATE" && record) {
        return await handlePhoneCallUpdate(admin, record, oldRecord);
      }

      if (
        table === "game_invites" &&
        (webhookOp === "INSERT" || webhookOp === "UPDATE") &&
        record
      ) {
        return await handleGameInvite(admin, record, oldRecord, webhookOp);
      }

      return jsonResponse({
        ok: true,
        skipped: true,
        reason: `unhandled_webhook:${table}:${webhookOp}`,
      });
    }

    // 4. Direct service/cron event payloads
    switch (rawBody.type) {
      case "MESSAGE_NEW":
        return await handleMessageNew(
          admin,
          isPlainObject(rawBody.record) ? rawBody.record : rawBody
        );
      case "MESSAGE_DELETED":
        return await handleMessageDeleted(
          admin,
          isPlainObject(rawBody.old_record)
            ? rawBody.old_record
            : isPlainObject(rawBody.record)
            ? rawBody.record
            : rawBody
        );
      case "READ_HISTORY":
        return await handleParticipantUpdate(
          admin,
          isPlainObject(rawBody.record) ? rawBody.record : rawBody,
          isPlainObject(rawBody.old_record) ? rawBody.old_record : null,
          "READ_HISTORY"
        );
      case "MESSAGE_MUTED":
        return await handleParticipantUpdate(
          admin,
          isPlainObject(rawBody.record) ? rawBody.record : rawBody,
          isPlainObject(rawBody.old_record) ? rawBody.old_record : null,
          "MESSAGE_MUTED"
        );
      case "PHONE_CALL_REQUEST":
        return await handlePhoneCallRequest(
          admin,
          isPlainObject(rawBody.record) ? rawBody.record : rawBody,
          false
        );
      case "PHONE_CALL_CANCEL":
      case "PHONE_CALL_ANSWERED_ELSEWHERE":
        return await handlePhoneCallUpdate(
          admin,
          isPlainObject(rawBody.record) ? rawBody.record : rawBody,
          isPlainObject(rawBody.old_record) ? rawBody.old_record : null
        );
      default:
        return jsonResponse(
          { error: `Unsupported event type: ${String(rawBody.type ?? "unknown")}` },
          400
        );
    }
  } catch (err) {
    console.error("dispatch-push-notification error:", err);
    return jsonResponse(
      { error: err instanceof Error ? err.message : "Internal server error" },
      500
    );
  }
});
