import { API_BASE_URL } from "./apiConfig";

export type StudentChangeRequestType = "add_student" | "remove_student";

export interface StudentChangeRequestMetadata {
  request_type?: StudentChangeRequestType | string;
  register_number?: string;
  student_name?: string;
  department?: string;
  year?: string;
  section?: string;
  batch?: string;
  accommodation_type?: string;
  student_data?: Record<string, any>;
  reason?: string;
  decision?: "approve" | "reject";
  decided_at?: string;
  decided_by?: string;
  completed_at?: string;
  local_only?: boolean;
}

export interface StudentChangeRequestRecord {
  id?: number;
  request_id: string;
  manager_username: string;
  manager_name: string;
  institution: string;
  subject: string;
  message: string;
  status: string; // "Pending Approval" | "Approved" | "Rejected" | "Completed" | "Sent" | "Viewed" | "Replied"
  created_at: string;
  admin_viewed_at?: string | null;
  admin_username?: string | null;
  admin_name?: string | null;
  reply_message?: string | null;
  replied_at?: string | null;
  metadata?: StudentChangeRequestMetadata;
}

const LOCAL_STORAGE_KEY = "campus_secure_student_change_requests";
const CHANGE_EVENT = "campus-secure-student-requests-updated";
export const APPROVAL_PANEL_EVENT = "campus-secure-toggle-approval-requests";

export function triggerApprovalRequestsPanel() {
  window.dispatchEvent(new CustomEvent(APPROVAL_PANEL_EVENT));
}

function readLocalRequests(): StudentChangeRequestRecord[] {
  try {
    const raw = localStorage.getItem(LOCAL_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function writeLocalRequests(items: StudentChangeRequestRecord[]) {
  try {
    localStorage.setItem(LOCAL_STORAGE_KEY, JSON.stringify(items));
    window.dispatchEvent(new CustomEvent(CHANGE_EVENT));
  } catch {
    // ignore storage quota errors
  }
}

export function subscribeStudentChangeRequests(listener: () => void): () => void {
  const handler = () => listener();
  window.addEventListener(CHANGE_EVENT, handler);
  window.addEventListener("storage", handler);
  return () => {
    window.removeEventListener(CHANGE_EVENT, handler);
    window.removeEventListener("storage", handler);
  };
}

export function isStudentChangeRequest(req: any): req is StudentChangeRequestRecord {
  const t = req?.metadata?.request_type;
  return t === "add_student" || t === "remove_student";
}

export function getStudentChangeRequestLabel(req: any): string {
  const t = req?.metadata?.request_type;
  if (t === "add_student") return "Add Student Request";
  if (t === "remove_student") return "Remove Student Request";
  return "Request from Manager";
}

export function generateLocalRequestId(): string {
  const d = new Date();
  const pad = (n: number) => String(n).padStart(2, "0");
  const datePart = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}`;
  const rand = Math.floor(1000 + Math.random() * 9000);
  return `REQ-${datePart}-${rand}`;
}

export function mergeWithLocalRequests(remote: any[]): StudentChangeRequestRecord[] {
  const local = readLocalRequests();
  const byId = new Map<string, StudentChangeRequestRecord>();

  if (Array.isArray(remote)) {
    for (const item of remote) {
      if (item && item.request_id) {
        byId.set(item.request_id, item);
      }
    }
  }

  for (const item of local) {
    if (!item || !item.request_id) continue;
    const existing = byId.get(item.request_id);
    if (!existing) {
      byId.set(item.request_id, item);
    } else if (
      // Prefer local status if remote backend does not support decision/completion metadata yet
      !existing.metadata?.request_type &&
      item.metadata?.request_type
    ) {
      byId.set(item.request_id, {
        ...existing,
        ...item,
        metadata: { ...existing.metadata, ...item.metadata },
      });
    } else if (
      item.status === "Completed" &&
      existing.status === "Approved"
    ) {
      byId.set(item.request_id, { ...existing, status: "Completed", metadata: { ...existing.metadata, ...item.metadata } });
    } else if (
      (item.status === "Approved" || item.status === "Rejected") &&
      (existing.status === "Pending Approval" || existing.status === "Sent" || existing.status === "Viewed")
    ) {
      byId.set(item.request_id, {
        ...existing,
        status: item.status,
        reply_message: item.reply_message ?? existing.reply_message,
        admin_name: item.admin_name ?? existing.admin_name,
        replied_at: item.replied_at ?? existing.replied_at,
        metadata: { ...existing.metadata, ...item.metadata },
      });
    }
  }

  return Array.from(byId.values()).sort((a, b) =>
    String(b.created_at || "").localeCompare(String(a.created_at || "")),
  );
}

export async function fetchAllManagerRequests(managerUsername?: string): Promise<StudentChangeRequestRecord[]> {
  const url = managerUsername
    ? `${API_BASE_URL}/api/v1/manager-requests/?manager_username=${encodeURIComponent(managerUsername)}`
    : `${API_BASE_URL}/api/v1/manager-requests/`;
  let remote: any[] = [];
  try {
    const resp = await fetch(url);
    if (resp.ok) {
      const data = await resp.json();
      if (Array.isArray(data)) remote = data;
    }
  } catch {
    // fallback to local only
  }
  return mergeWithLocalRequests(remote);
}

export async function submitStudentChangeRequest(params: {
  requestType: StudentChangeRequestType;
  managerName: string;
  managerUsername?: string;
  institution: string;
  studentData: Record<string, any>;
  reason: string;
}): Promise<{ request: StudentChangeRequestRecord; auditLogs: any[] }> {
  const { requestType, managerName, institution, studentData, reason } = params;
  const managerUsername = params.managerUsername || "manager";
  const regNo = String(studentData.registerNumber || studentData.register_number || "").trim().toUpperCase();
  const studentName = String(studentData.name || "").trim();
  const subject =
    requestType === "add_student"
      ? `Add Student: ${studentName} (${regNo})`
      : `Remove Student: ${studentName} (${regNo})`;
  const message =
    reason.trim() ||
    (requestType === "add_student"
      ? `Requesting Super admin approval to add student ${studentName} (${regNo}) to ${institution}.`
      : `Requesting Super admin approval to remove student ${studentName} (${regNo}) from ${institution}.`);

  const metadata: StudentChangeRequestMetadata = {
    request_type: requestType,
    register_number: regNo,
    student_name: studentName,
    department: studentData.department || "",
    year: studentData.year || studentData.year_roman || "",
    section: studentData.section || "",
    batch: studentData.batch || "",
    accommodation_type: studentData.accommodationType || studentData.residence_type || "Day Scholar",
    student_data: studentData,
    reason: message,
  };

  let saved: StudentChangeRequestRecord | null = null;
  let auditLogs: any[] = [];

  try {
    const resp = await fetch(`${API_BASE_URL}/api/v1/manager-requests/`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        subject,
        message: message.slice(0, 500),
        manager_name: managerName,
        manager_username: managerUsername,
        institution,
        metadata,
      }),
    });
    if (resp.ok) {
      const data = await resp.json();
      if (data?.request) {
        saved = {
          ...data.request,
          status:
            data.request.status === "Sent" && !data.request.metadata?.request_type
              ? "Pending Approval"
              : data.request.status,
          metadata: { ...metadata, ...(data.request.metadata || {}) },
        };
      }
      if (Array.isArray(data?.audit_logs)) auditLogs = data.audit_logs;
    }
  } catch {
    // Fallback to local queue below
  }

  if (!saved) {
    const nowIso = new Date().toISOString();
    saved = {
      request_id: generateLocalRequestId(),
      manager_username: managerUsername,
      manager_name: managerName,
      institution,
      subject,
      message: message.slice(0, 500),
      status: "Pending Approval",
      created_at: nowIso,
      metadata: { ...metadata, local_only: true },
    };
  }

  const local = readLocalRequests();
  writeLocalRequests([saved, ...local.filter(r => r.request_id !== saved!.request_id)]);

  return { request: saved, auditLogs };
}

export async function decideStudentChangeRequest(params: {
  request: StudentChangeRequestRecord;
  decision: "approve" | "reject";
  replyMessage: string;
  adminName?: string;
  adminUsername?: string;
}): Promise<{ request: StudentChangeRequestRecord; auditLogs: any[] }> {
  const { request, decision } = params;
  const adminName = params.adminName || "A. Balaji";
  const adminUsername = params.adminUsername || "admin";
  const trimmedReply = params.replyMessage.trim();
  const finalReply =
    trimmedReply ||
    (decision === "approve"
      ? "Approved by Super admin. Institute Manager may now complete this student action."
      : "Rejected by Super admin.");

  let updated: StudentChangeRequestRecord | null = null;
  let auditLogs: any[] = [];

  if (!request.metadata?.local_only) {
    try {
      const resp = await fetch(`${API_BASE_URL}/api/v1/manager-requests/${request.request_id}/decision`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          decision,
          reply_message: finalReply,
          admin_name: adminName,
          admin_username: adminUsername,
        }),
      });
      if (resp.ok) {
        const data = await resp.json();
        if (data?.request) updated = data.request;
        if (Array.isArray(data?.audit_logs)) auditLogs = data.audit_logs;
      }
    } catch {
      // fallback to local update
    }
  }

  const nowIso = new Date().toISOString();
  const newStatus = decision === "approve" ? "Approved" : "Rejected";
  const finalRecord: StudentChangeRequestRecord = updated || {
    ...request,
    status: newStatus,
    admin_name: adminName,
    admin_username: adminUsername,
    reply_message: finalReply,
    replied_at: nowIso,
    metadata: {
      ...(request.metadata || {}),
      decision,
      decided_at: nowIso,
      decided_by: adminName,
    },
  };

  const local = readLocalRequests();
  writeLocalRequests([finalRecord, ...local.filter(r => r.request_id !== finalRecord.request_id)]);

  return { request: finalRecord, auditLogs };
}

export async function markStudentChangeRequestCompleted(
  requestId: string,
): Promise<StudentChangeRequestRecord | null> {
  const local = readLocalRequests();
  const existing = local.find(r => r.request_id === requestId);

  if (!existing?.metadata?.local_only) {
    try {
      await fetch(`${API_BASE_URL}/api/v1/manager-requests/${requestId}/complete`, {
        method: "POST",
      });
    } catch {
      // keep local state updated
    }
  }

  const nowIso = new Date().toISOString();
  if (existing) {
    const updated: StudentChangeRequestRecord = {
      ...existing,
      status: "Completed",
      metadata: { ...(existing.metadata || {}), completed_at: nowIso },
    };
    writeLocalRequests([updated, ...local.filter(r => r.request_id !== requestId)]);
    return updated;
  }
  return null;
}
