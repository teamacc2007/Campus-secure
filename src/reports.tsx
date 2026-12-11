import { useEffect, useState } from "react";
import {
  AlertTriangle,
  CheckCircle2,
  Clock3,
  FileText,
  MapPin,
  Phone,
  Search,
  Send,
  ShieldAlert,
  ShieldCheck,
  UserCheck,
  X,
  XCircle,
} from "lucide-react";
import { API_BASE_URL } from "./apiConfig";
import { getStoredSession } from "./authSession";
import { useLanguage } from "./i18n";
import { getPhotoDeviationClass } from "./photoTheme";
import { parseBackendUtcDate } from "./timeUtils";
import { VoiceCommentField } from "./voiceToText";

export type ReportClassification = "AUTHORISED" | "UNAUTHORISED";
export type ReportStatus = "PENDING REVIEW" | "ESCALATED TO CSO" | "ACTION TAKEN" | "REVOKED";

export interface ReportHistoryEntry {
  id: number;
  report_id: string;
  action_type: string;
  actor_user_id?: number | null;
  actor_name: string;
  actor_role: string;
  actor_identifier?: string | null;
  comments: string;
  previous_status?: string | null;
  new_status: string;
  action_timestamp: string;
}

export interface SecurityReport {
  id: number;
  report_id: string;
  client_submission_id?: string | null;
  classification: ReportClassification;
  person_name: string;
  mobile_number: string;
  register_number?: string | null;
  authorisation_details?: Record<string, any> | null;
  location_block: string;
  security_comments: string;
  proof_photo?: string | null;
  reported_by_user_id?: number | null;
  reported_by_name: string;
  reported_by_username: string;
  reported_by_role: string;
  reported_by_identifier?: string | null;
  status: ReportStatus;
  maintenance_comments?: string | null;
  maintenance_by_name?: string | null;
  maintenance_by_id?: string | null;
  maintenance_at?: string | null;
  supervisor_comments?: string | null;
  supervisor_name?: string | null;
  supervisor_id?: string | null;
  escalated_at?: string | null;
  cso_comments?: string | null;
  cso_name?: string | null;
  cso_id?: string | null;
  action_taken_at?: string | null;
  revocation_reason?: string | null;
  revoked_by_name?: string | null;
  revoked_by_role?: string | null;
  revoked_at?: string | null;
  created_at: string;
  updated_at?: string | null;
  history: ReportHistoryEntry[];
}

export interface AuthorisedLookupResult {
  classification: "AUTHORISED";
  person_name: string;
  register_number: string;
  mobile_number: string;
  authorisation_details: Record<string, any>;
}

async function getAuthToken(): Promise<string> {
  try {
    const stored = await getStoredSession();
    if (stored?.token) return stored.token;
  } catch {
    // fallback below
  }
  try {
    return localStorage.getItem("campus_token") || "";
  } catch {
    return "";
  }
}

async function apiRequest<T>(path: string, options: RequestInit = {}): Promise<T> {
  const token = await getAuthToken();
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    ...(options.headers as Record<string, string> | undefined),
  };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const res = await fetch(`${API_BASE_URL}${path}`, {
    ...options,
    headers,
  });

  if (!res.ok) {
    let detail = `Request failed (${res.status})`;
    try {
      const body = await res.json();
      if (typeof body?.detail === "string") {
        detail = body.detail;
      } else if (Array.isArray(body?.detail) && body.detail[0]?.msg) {
        detail = body.detail[0].msg;
      }
    } catch {
      // keep default status message
    }
    throw new Error(detail);
  }

  return res.json() as Promise<T>;
}

export function fetchReports(statusFilter?: string): Promise<SecurityReport[]> {
  const qs = statusFilter ? `?status=${encodeURIComponent(statusFilter)}` : "";
  return apiRequest<SecurityReport[]>(`/api/v1/reports/${qs}`);
}

export function lookupAuthorisedPerson(identifier: string): Promise<AuthorisedLookupResult> {
  return apiRequest<AuthorisedLookupResult>(`/api/v1/reports/lookup/${encodeURIComponent(identifier.trim())}`);
}

export function submitSecurityReport(payload: {
  classification: ReportClassification;
  person_name?: string;
  mobile_number?: string;
  register_number?: string;
  location_block?: string;
  comments?: string;
  proof_photo?: string;
  notify_cso?: boolean;
  client_submission_id?: string;
}): Promise<SecurityReport> {
  return apiRequest<SecurityReport>("/api/v1/reports/", {
    method: "POST",
    body: JSON.stringify({ ...payload, comments: payload.comments ?? "" }),
  });
}

export function submitDirectActionReport(payload: {
  classification?: ReportClassification;
  person_name?: string;
  mobile_number?: string;
  register_number?: string;
  location_block?: string;
  action_taken: string;
  notes?: string;
  proof_photo?: string;
  client_submission_id?: string;
}): Promise<SecurityReport> {
  return apiRequest<SecurityReport>("/api/v1/reports/action-report", {
    method: "POST",
    body: JSON.stringify(payload),
  });
}

export function recordMaintenanceAction(reportId: string, comments: string): Promise<SecurityReport> {
  return apiRequest<SecurityReport>(`/api/v1/reports/${encodeURIComponent(reportId)}/maintenance`, {
    method: "POST",
    body: JSON.stringify({ comments }),
  });
}

export function escalateSecurityReport(reportId: string, comments: string): Promise<SecurityReport> {
  return apiRequest<SecurityReport>(`/api/v1/reports/${encodeURIComponent(reportId)}/escalate`, {
    method: "POST",
    body: JSON.stringify({ comments }),
  });
}

export function takeCsoReportAction(reportId: string, comments: string): Promise<SecurityReport> {
  return apiRequest<SecurityReport>(`/api/v1/reports/${encodeURIComponent(reportId)}/action`, {
    method: "POST",
    body: JSON.stringify({ comments }),
  });
}

export function revokeSecurityReport(reportId: string, reason: string): Promise<SecurityReport> {
  return apiRequest<SecurityReport>(`/api/v1/reports/${encodeURIComponent(reportId)}/revoke`, {
    method: "POST",
    body: JSON.stringify({ reason }),
  });
}

export function formatReportTimestamp(iso?: string | null): string {
  if (!iso) return "—";
  const date = parseBackendUtcDate(iso);
  if (!date) return iso.replace("T", " ").slice(0, 19);
  return date.toLocaleString(undefined, {
    year: "numeric",
    month: "short",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });
}

export function reportStatusTone(status: string): "amber" | "blue" | "green" | "red" {
  switch (status) {
    case "ESCALATED TO CSO":
      return "blue";
    case "ACTION TAKEN":
      return "green";
    case "REVOKED":
      return "red";
    default:
      return "amber";
  }
}

export function generateClientSubmissionId(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }
  return `rpt-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

function formatAuthDetailLabel(key: string): string {
  return key
    .replace(/_/g, " ")
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

export function ReportFormModal({
  isOpen,
  onClose,
  initialClassification,
  authorisedRegisterNumber,
  authorisedFallback,
  defaultLocation = "Main Gate",
  onSubmitted,
}: {
  isOpen: boolean;
  onClose: () => void;
  initialClassification: ReportClassification;
  authorisedRegisterNumber?: string | null;
  authorisedFallback?: {
    name?: string;
    registerNumber?: string;
    mobileNumber?: string;
    authorisationDetails?: Record<string, any>;
  } | null;
  defaultLocation?: string;
  onSubmitted?: (report: SecurityReport) => void;
}) {
  const { tr } = useLanguage();
  const [classification, setClassification] = useState<ReportClassification>(initialClassification);
  const [personName, setPersonName] = useState("");
  const [mobileNumber, setMobileNumber] = useState("");
  const [registerInput, setRegisterInput] = useState(authorisedRegisterNumber || "");
  const [comments, setComments] = useState("");
  const [lookupData, setLookupData] = useState<AuthorisedLookupResult | null>(null);
  const [lookupLoading, setLookupLoading] = useState(false);
  const [lookupError, setLookupError] = useState("");
  const [submitError, setSubmitError] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [submittedReport, setSubmittedReport] = useState<SecurityReport | null>(null);
  const [clientSubmissionId, setClientSubmissionId] = useState(generateClientSubmissionId);

  const performLookup = async (reg: string) => {
    const cleaned = reg.trim();
    if (!cleaned) {
      setLookupError(tr("Enter a Register Number / ID to fetch details.", "விவரங்களைப் பெற பதிவு எண் / அடையாள எண்ணை உள்ளிடவும்."));
      return;
    }
    setLookupLoading(true);
    setLookupError("");
    try {
      const data = await lookupAuthorisedPerson(cleaned);
      setLookupData(data);
    } catch (err: any) {
      setLookupData(null);
      setLookupError(err?.message || tr("Unable to fetch person record from database.", "தரவுத்தளத்திலிருந்து நபர் விவரங்களைப் பெற முடியவில்லை."));
    } finally {
      setLookupLoading(false);
    }
  };

  useEffect(() => {
    if (!isOpen) return;
    setClassification(initialClassification);
    setPersonName("");
    setMobileNumber("");
    setRegisterInput(authorisedRegisterNumber || "");
    setComments("");
    setLookupData(null);
    setLookupError("");
    setSubmitError("");
    setIsSubmitting(false);
    setSubmittedReport(null);
    setClientSubmissionId(generateClientSubmissionId());

    if (initialClassification === "AUTHORISED" && authorisedRegisterNumber) {
      void performLookup(authorisedRegisterNumber);
    }
  }, [isOpen, initialClassification, authorisedRegisterNumber]);

  if (!isOpen) return null;

  const activeAuthRecord = lookupData
    ? lookupData
    : authorisedFallback && authorisedRegisterNumber && registerInput.trim().toLowerCase() === authorisedRegisterNumber.trim().toLowerCase()
    ? {
        classification: "AUTHORISED" as const,
        person_name: authorisedFallback.name || "",
        register_number: authorisedFallback.registerNumber || authorisedRegisterNumber,
        mobile_number: authorisedFallback.mobileNumber || tr("Fetching from record...", "பதிவிலிருந்து பெறப்படுகிறது..."),
        authorisation_details: authorisedFallback.authorisationDetails || {},
      }
    : null;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isSubmitting) return;
    setSubmitError("");

    const trimmedComments = comments.trim();
    if (!trimmedComments) {
      setSubmitError(tr("Comments / description is mandatory and cannot be empty.", "கருத்துகள் / விளக்கம் கட்டாயம்; காலியாக விட முடியாது."));
      return;
    }

    if (classification === "UNAUTHORISED") {
      const trimmedName = personName.trim();
      const trimmedMobile = mobileNumber.trim();
      if (!trimmedName) {
        setSubmitError(tr("Name is mandatory for an unauthorised person.", "அனுமதியற்ற நபருக்கு பெயர் கட்டாயம்."));
        return;
      }
      if (!trimmedMobile || trimmedMobile.replace(/\D/g, "").length < 7) {
        setSubmitError(tr("Please enter a valid mobile number.", "சரியான கைபேசி எண்ணை உள்ளிடவும்."));
        return;
      }

      setIsSubmitting(true);
      try {
        const created = await submitSecurityReport({
          classification: "UNAUTHORISED",
          person_name: trimmedName,
          mobile_number: trimmedMobile,
          location_block: defaultLocation,
          comments: trimmedComments,
          client_submission_id: clientSubmissionId,
        });
        setSubmittedReport(created);
        onSubmitted?.(created);
      } catch (err: any) {
        setSubmitError(err?.message || tr("Failed to submit report.", "அறிக்கையை சமர்ப்பிக்க முடியவில்லை."));
      } finally {
        setIsSubmitting(false);
      }
      return;
    }

    // CASE B: AUTHORISED
    const targetReg = (lookupData?.register_number || registerInput).trim();
    if (!targetReg) {
      setSubmitError(tr("Register Number / ID is required to fetch authorised person details.", "அங்கீகரிக்கப்பட்ட நபரின் விவரங்களைப் பெற பதிவு எண் / ID கட்டாயம்."));
      return;
    }
    if (!lookupData) {
      setSubmitError(tr("Please fetch and verify a valid database record before submitting.", "சமர்ப்பிக்கும் முன் தரவுத்தள பதிவைப் பெற்று சரிபார்க்கவும்."));
      return;
    }

    setIsSubmitting(true);
    try {
      const created = await submitSecurityReport({
        classification: "AUTHORISED",
        register_number: targetReg,
        location_block: defaultLocation,
        comments: trimmedComments,
        client_submission_id: clientSubmissionId,
      });
      setSubmittedReport(created);
      onSubmitted?.(created);
    } catch (err: any) {
      setSubmitError(err?.message || tr("Failed to submit report.", "அறிக்கையை சமர்ப்பிக்க முடியவில்லை."));
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="dialog-backdrop report-modal-backdrop" role="presentation" onClick={() => !isSubmitting && onClose()}>
      <section
        className="dialog-card report-modal-card"
        role="dialog"
        aria-modal="true"
        aria-labelledby="security-report-modal-title"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="report-modal-header">
          <div className="report-modal-title-group">
            <span className="report-modal-icon">
              <ShieldAlert size={18} />
            </span>
            <div>
              <h3 id="security-report-modal-title">{tr("Submit Security Report", "பாதுகாப்பு அறிக்கை சமர்ப்பி")}</h3>
              <p>{tr("Direct routing to Supervisor & CSO Portals", "மேற்பார்வையாளர் & CSO தளங்களுக்கு நேரடி அனுப்புதல்")}</p>
            </div>
          </div>
          <button
            type="button"
            className="report-modal-close"
            onClick={onClose}
            disabled={isSubmitting}
            aria-label={tr("Close", "மூடு")}
          >
            <X size={18} />
          </button>
        </div>

        {submittedReport ? (
          <div className="report-submit-success">
            <div className="report-success-banner">
              <CheckCircle2 size={24} />
              <div>
                <strong>{tr("Report Submitted Successfully", "அறிக்கை வெற்றிகரமாக சமர்ப்பிக்கப்பட்டது")}</strong>
                <p>{tr("Routed directly to both CSO Portal and Supervisor Portal.", "CSO தளம் மற்றும் மேற்பார்வையாளர் தளம் இரண்டிலும் நேரடியாகப் பகிரப்பட்டது.")}</p>
              </div>
            </div>
            <dl className="report-kv-grid">
              <div>
                <dt>{tr("Report ID", "அறிக்கை எண்")}</dt>
                <dd><strong>{submittedReport.report_id}</strong></dd>
              </div>
              <div>
                <dt>{tr("Status", "நிலை")}</dt>
                <dd><span className="status amber">{submittedReport.status}</span></dd>
              </div>
              <div>
                <dt>{tr("Classification", "வகைப்பாடு")}</dt>
                <dd>{submittedReport.classification}</dd>
              </div>
              <div>
                <dt>{tr("Person", "நபர்")}</dt>
                <dd>{submittedReport.person_name}</dd>
              </div>
              {submittedReport.register_number && (
                <div>
                  <dt>{tr("Register Number / ID", "பதிவு எண் / ID")}</dt>
                  <dd>{submittedReport.register_number}</dd>
                </div>
              )}
              <div>
                <dt>{tr("Mobile Number", "கைபேசி எண்")}</dt>
                <dd>{submittedReport.mobile_number}</dd>
              </div>
              <div className="full-span">
                <dt>{tr("Security Comments", "பாதுகாப்பு கருத்துகள்")}</dt>
                <dd>{submittedReport.security_comments}</dd>
              </div>
            </dl>
            <div className="dialog-actions">
              <button type="button" className="btn btn-primary" onClick={onClose}>
                {tr("Done", "முடிந்தது")}
              </button>
            </div>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="report-form-body">
            <div className="report-classification-row" role="group" aria-label={tr("Person Status", "நபர் நிலை")}>
              <button
                type="button"
                className={`report-class-pill ${classification === "AUTHORISED" ? "active auth" : ""}`}
                onClick={() => {
                  setClassification("AUTHORISED");
                  setSubmitError("");
                  if (registerInput.trim() && !lookupData) {
                    void performLookup(registerInput);
                  }
                }}
              >
                <UserCheck size={15} />
                {tr("AUTHORISED PERSON", "அங்கீகரிக்கப்பட்ட நபர்")}
              </button>
              <button
                type="button"
                className={`report-class-pill ${classification === "UNAUTHORISED" ? "active unauth" : ""}`}
                onClick={() => {
                  setClassification("UNAUTHORISED");
                  setSubmitError("");
                }}
              >
                <ShieldAlert size={15} />
                {tr("UNAUTHORISED PERSON", "அனுமதியற்ற நபர்")}
              </button>
            </div>

            {classification === "UNAUTHORISED" ? (
              <div className="report-fields-stack">
                <label className="field">
                  <span>{tr("Person Name", "நபரின் பெயர்")} *</span>
                  <VoiceCommentField
                    fieldId="security-report-person-name"
                    as="input"
                    value={personName}
                    onChangeValue={setPersonName}
                    placeholder={tr("Enter full name", "முழு பெயரை உள்ளிடவும்")}
                    required
                  />
                </label>
                <label className="field">
                  <span>{tr("Mobile Number", "கைபேசி எண்")} *</span>
                  <VoiceCommentField
                    fieldId="security-report-mobile-number"
                    as="input"
                    inputType="tel"
                    value={mobileNumber}
                    onChangeValue={setMobileNumber}
                    placeholder={tr("e.g. +91 98765 43210", "எ.கா. +91 98765 43210")}
                    required
                  />
                </label>
              </div>
            ) : (
              <div className="report-authorised-box">
                {!authorisedRegisterNumber && (
                  <div className="report-lookup-row">
                    <label className="field" style={{ flex: 1 }}>
                      <span>{tr("Register Number / Staff ID", "பதிவு எண் / பணியாளர் ID")} *</span>
                      <VoiceCommentField
                        fieldId="security-report-register-lookup"
                        as="input"
                        autoCapitalize="characters"
                        value={registerInput}
                        onChangeValue={setRegisterInput}
                        placeholder={tr("e.g. 22MBBS041", "எ.கா. 22MBBS041")}
                      />
                    </label>
                    <button
                      type="button"
                      className="btn btn-secondary report-lookup-btn"
                      onClick={() => void performLookup(registerInput)}
                      disabled={lookupLoading}
                    >
                      <Search size={15} />
                      {lookupLoading ? tr("Fetching...", "பெறப்படுகிறது...") : tr("Fetch", "பெறு")}
                    </button>
                  </div>
                )}

                {lookupLoading && (
                  <div className="report-info-note">
                    {tr("Fetching verified details from database...", "தரவுத்தளத்திலிருந்து சரிபார்க்கப்பட்ட விவரங்கள் பெறப்படுகின்றன...")}
                  </div>
                )}

                {lookupError && (
                  <div className="report-error-banner">
                    <AlertTriangle size={15} />
                    <span>{lookupError}</span>
                  </div>
                )}

                {activeAuthRecord && (
                  <div className="report-verified-card">
                    <div className="report-verified-badge">
                      <ShieldCheck size={15} />
                      <span>{tr("Verified Database Record (Read-Only)", "சரிபார்க்கப்பட்ட தரவுத்தள பதிவு")}</span>
                    </div>
                    <dl className="report-kv-grid">
                      <div>
                        <dt>{tr("Name", "பெயர்")}</dt>
                        <dd><strong>{activeAuthRecord.person_name}</strong></dd>
                      </div>
                      <div>
                        <dt>{tr("Register Number / ID", "பதிவு எண் / ID")}</dt>
                        <dd>{activeAuthRecord.register_number}</dd>
                      </div>
                      <div>
                        <dt>{tr("Mobile Number", "கைபேசி எண்")}</dt>
                        <dd>{activeAuthRecord.mobile_number}</dd>
                      </div>
                      {Object.entries(activeAuthRecord.authorisation_details || {}).map(([key, val]) => {
                        if (val === null || val === undefined || val === "") return null;
                        if (key === "register_number" || key === "authorisation_status") return null;
                        return (
                          <div key={key}>
                            <dt>{formatAuthDetailLabel(key)}</dt>
                            <dd>{String(val)}</dd>
                          </div>
                        );
                      })}
                    </dl>
                  </div>
                )}
              </div>
            )}

            <label className="field">
              <span>{tr("Comments / Description", "கருத்துகள் / விளக்கம்")} *</span>
              <VoiceCommentField
                fieldId="security-report-comments"
                value={comments}
                onChangeValue={(val) => {
                  setComments(val);
                  if (val.trim()) setSubmitError("");
                }}
                rows={3}
                placeholder={tr(
                  "Describe the incident or observation (English or தமிழ் speech supported)...",
                  "சம்பவம் அல்லது கவனிக்கப்பட்டதை விவரிக்கவும் (தமிழ் அல்லது ஆங்கிலம் பேசலாம்)..."
                )}
              />
            </label>

            {submitError && (
              <div className="report-error-banner">
                <AlertTriangle size={15} />
                <span>{submitError}</span>
              </div>
            )}

            <div className="dialog-actions">
              <button type="button" className="btn btn-secondary" onClick={onClose} disabled={isSubmitting}>
                {tr("Cancel", "ரத்து செய்")}
              </button>
              <button type="submit" className="btn btn-report-red" disabled={isSubmitting || (classification === "AUTHORISED" && lookupLoading)}>
                <Send size={15} />
                {isSubmitting ? tr("Submitting...", "சமர்ப்பிக்கப்படுகிறது...") : tr("Submit Report", "அறிக்கை சமர்ப்பி")}
              </button>
            </div>
          </form>
        )}
      </section>
    </div>
  );
}

export function ReportDetailModal({
  report,
  role,
  onClose,
  onReportUpdated,
}: {
  report: SecurityReport;
  role: "security" | "supervisor" | "cso" | "manager";
  onClose: () => void;
  onReportUpdated: (updated: SecurityReport) => void;
}) {
  const { tr } = useLanguage();
  const [actionMode, setActionMode] = useState<"escalate" | "action" | "revoke" | null>(null);
  const [actionText, setActionText] = useState("");
  const [actionError, setActionError] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);

  useEffect(() => {
    setActionMode(null);
    setActionText("");
    setActionError("");
    setIsSubmitting(false);
  }, [report.report_id, report.status]);

  const isRevoked = report.status === "REVOKED";
  const isActionTaken = report.status === "ACTION TAKEN";
  const isClosed = isRevoked || isActionTaken;

  const canSupervisorEscalate = role === "supervisor" && report.status === "PENDING REVIEW";
  const canCsoAct = role === "cso" && report.status === "ESCALATED TO CSO";
  const canCsoRevoke = role === "cso" && (report.status === "PENDING REVIEW" || report.status === "ESCALATED TO CSO");

  const submitWorkflowAction = async () => {
    if (!actionMode || isSubmitting) return;
    const cleaned = actionText.trim();
    if (!cleaned) {
      setActionError(
        actionMode === "revoke"
          ? tr("A mandatory revocation reason is required.", "ரத்து செய்வதற்கான காரணம் கட்டாயம்.")
          : actionMode === "action"
          ? tr("Please enter the report details.", "அறிக்கை விவரங்களை உள்ளிடவும்.")
          : tr("Mandatory comments are required before submitting.", "சமர்ப்பிக்கும் முன் கருத்துகள் கட்டாயம்.")
      );
      return;
    }

    setIsSubmitting(true);
    setActionError("");
    try {
      let updated: SecurityReport;
      if (actionMode === "escalate") {
        updated = await escalateSecurityReport(report.report_id, cleaned);
      } else if (actionMode === "action") {
        updated = await takeCsoReportAction(report.report_id, cleaned);
      } else {
        updated = await revokeSecurityReport(report.report_id, cleaned);
      }
      setActionMode(null);
      setActionText("");
      onReportUpdated(updated);
    } catch (err: any) {
      setActionError(err?.message || tr("Action failed. Please try again.", "செயல் தோல்வியடைந்தது. மீண்டும் முயற்சிக்கவும்."));
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="dialog-backdrop report-modal-backdrop" role="presentation" onClick={() => !isSubmitting && onClose()}>
      <section
        className="dialog-card report-modal-card report-detail-card"
        role="dialog"
        aria-modal="true"
        aria-labelledby="report-detail-title"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="report-modal-header">
          <div className="report-modal-title-group">
            <span className="report-modal-icon">
              <FileText size={18} />
            </span>
            <div>
              <h3 id="report-detail-title">{report.report_id}</h3>
              <p>
                {report.classification} · {formatReportTimestamp(report.created_at)}
              </p>
            </div>
          </div>
          <button type="button" className="report-modal-close" onClick={onClose} disabled={isSubmitting} aria-label={tr("Close", "மூடு")}>
            <X size={18} />
          </button>
        </div>

        <div className="report-detail-scroll">
          <div className="report-status-bar">
            <span className={`status ${reportStatusTone(report.status)}`}>{report.status}</span>
            <span className={`report-class-tag ${report.classification === "AUTHORISED" ? "auth" : "unauth"}`}>
              {report.classification}
            </span>
          </div>

          <dl className="report-kv-grid">
            <div>
              <dt>{tr("Person's Name", "நபரின் பெயர்")}</dt>
              <dd><strong>{report.person_name}</strong></dd>
            </div>
            <div>
              <dt>{tr("Mobile Number", "கைபேசி எண்")}</dt>
              <dd>{report.mobile_number}</dd>
            </div>
            {report.register_number && (
              <div>
                <dt>{tr("Register Number / ID", "பதிவு எண் / ID")}</dt>
                <dd>{report.register_number}</dd>
              </div>
            )}
            <div>
              <dt>{tr("Location", "இடம்")}</dt>
              <dd>{report.location_block}</dd>
            </div>
            <div>
              <dt>{tr("Reported By", "அறிக்கை அளித்தவர்")}</dt>
              <dd>{report.reported_by_name} ({report.reported_by_identifier || report.reported_by_username})</dd>
            </div>
            <div>
              <dt>{tr("Date & Time", "தேதி & நேரம்")}</dt>
              <dd>{formatReportTimestamp(report.created_at)}</dd>
            </div>
          </dl>

          {report.classification === "AUTHORISED" && report.authorisation_details && Object.keys(report.authorisation_details).length > 0 && (
            <div className="report-section-box">
              <h4>{tr("Authorisation Details", "அங்கீகார விவரங்கள்")}</h4>
              <dl className="report-kv-grid">
                {Object.entries(report.authorisation_details).map(([k, v]) => {
                  if (v === null || v === undefined || v === "" || k === "register_number" || k === "authorisation_status") return null;
                  return (
                    <div key={k}>
                      <dt>{formatAuthDetailLabel(k)}</dt>
                      <dd>{String(v)}</dd>
                    </div>
                  );
                })}
              </dl>
            </div>
          )}

          {report.security_comments.trim() && (
            <div className="report-section-box">
              <h4>{tr("Security Personnel Comments", "பாதுகாப்புப் பணியாளர் கருத்துகள்")}</h4>
              <p className="report-comment-text">{report.security_comments}</p>
            </div>
          )}

          {report.proof_photo && (
            <div className="report-section-box">
              <h4>{tr("Proof Photograph", "ஆதாரப் புகைப்படம்")}</h4>
              <img
                src={report.proof_photo}
                alt="Proof"
                className={getPhotoDeviationClass({
                  isUnauthorized: report.classification === "UNAUTHORISED",
                  accommodationType: report.authorisation_details?.residence_type,
                  routeNumber: report.authorisation_details?.bus_route,
                  transportationType: report.authorisation_details?.bus_route ? "College Bus" : undefined,
                })}
                style={{
                  width: "120px",
                  height: "120px",
                  objectFit: "cover",
                  borderRadius: "10px",
                  marginTop: "6px",
                }}
              />
            </div>
          )}

          {report.maintenance_comments && (
            <div className="report-section-box report-box-blue">
              <h4>{tr("Maintenance Query / Comments", "பராமரிப்பு கேள்வி / கருத்துகள்")}</h4>
              <p className="report-comment-text">{report.maintenance_comments}</p>
              <small>
                {report.maintenance_by_name} ({report.maintenance_by_id}) · {formatReportTimestamp(report.maintenance_at)}
              </small>
            </div>
          )}

          {report.supervisor_comments && (
            <div className={`report-section-box ${report.status === "ACTION TAKEN" && !report.cso_comments ? "report-box-green" : "report-box-blue"}`}>
              <h4>
                {report.status === "ACTION TAKEN" && !report.cso_comments
                  ? tr("Supervisor Report", "மேற்பார்வையாளர் அறிக்கை")
                  : tr("Supervisor Escalation Comments", "மேற்பார்வையாளர் மேல்முறையீட்டு கருத்துகள்")}
              </h4>
              <p className="report-comment-text">{report.supervisor_comments}</p>
              <small>
                {report.supervisor_name} ({report.supervisor_id}) · {formatReportTimestamp(report.escalated_at || report.action_taken_at)}
              </small>
            </div>
          )}

          {report.cso_comments && (
            <div className="report-section-box report-box-green">
              <h4>{tr("CSO Final Report", "CSO இறுதி அறிக்கை")}</h4>
              <p className="report-comment-text">{report.cso_comments}</p>
              <small>
                {report.cso_name} ({report.cso_id}) · {formatReportTimestamp(report.action_taken_at)}
              </small>
            </div>
          )}

          {report.revocation_reason && (
            <div className="report-section-box report-box-red">
              <h4>{tr("Revocation Reason", "ரத்து செய்வதற்கான காரணம்")}</h4>
              <p className="report-comment-text">{report.revocation_reason}</p>
              <small>
                {report.revoked_by_name} ({report.revoked_by_role?.toUpperCase()}) · {formatReportTimestamp(report.revoked_at)}
              </small>
            </div>
          )}

          {isClosed && (
            <div className="report-closed-notice">
              <XCircle size={15} />
              <span>
                {isRevoked
                  ? tr("This report is REVOKED. No further escalation or action is permitted.", "இந்த அறிக்கை ரத்து செய்யப்பட்டது. மேலும் எந்த நடவடிக்கையும் அனுமதிக்கப்படாது.")
                  : tr("This report is CLOSED (ACTION TAKEN). No further modification is permitted.", "இந்த அறிக்கை முடிக்கப்பட்டது (நடவடிக்கை எடுக்கப்பட்டது).")}
              </span>
            </div>
          )}

          {actionMode && (
            <div className="report-action-editor">
              {actionMode === "escalate" && (
                <div className="report-verified-card">
                  <dl className="report-kv-grid">
                    <div>
                      <dt>{tr("Person's Name", "நபரின் பெயர்")}</dt>
                      <dd><strong>{report.person_name}</strong></dd>
                    </div>
                    <div>
                      <dt>{tr("Mobile Number", "கைபேசி எண்")}</dt>
                      <dd>{report.mobile_number}</dd>
                    </div>
                    {report.register_number && (
                      <div>
                        <dt>{tr("Register Number / ID", "பதிவு எண் / ID")}</dt>
                        <dd>{report.register_number}</dd>
                      </div>
                    )}
                    <div>
                      <dt>{tr("Classification", "வகைப்பாடு")}</dt>
                      <dd>{report.classification}</dd>
                    </div>
                  </dl>
                </div>
              )}

              <label className="field">
                <span>
                  {actionMode === "escalate"
                    ? tr("Supervisor Escalation Comments", "மேற்பார்வையாளர் மேல்முறையீட்டு கருத்துகள்")
                    : actionMode === "action"
                    ? tr("Report", "அறிக்கை")
                    : tr("Why is this report / restriction being revoked?", "இந்த அறிக்கை / கட்டுப்பாடு ஏன் ரத்து செய்யப்படுகிறது?")}{" "}
                  *
                </span>
                <VoiceCommentField
                  fieldId={`report-action-voice-${report.report_id}-${actionMode}`}
                  value={actionText}
                  onChangeValue={(val) => {
                    setActionText(val);
                    if (val.trim()) setActionError("");
                  }}
                  rows={3}
                  placeholder={
                    actionMode === "revoke"
                      ? tr("Enter mandatory revocation reason (English or தமிழ்)...", "ரத்து செய்வதற்கான காரணத்தை உள்ளிடவும் (தமிழ் அல்லது ஆங்கிலம்)...")
                      : actionMode === "action"
                      ? tr("Enter report details (English or தமிழ் speech supported)...", "அறிக்கை விவரங்களை உள்ளிடவும் (தமிழ் அல்லது ஆங்கிலம் பேசலாம்)...")
                      : tr("Enter mandatory comments (English or தமிழ்)...", "கருத்துகளை உள்ளிடவும் (தமிழ் அல்லது ஆங்கிலம்)...")
                  }
                />
              </label>
              {actionError && (
                <div className="report-error-banner">
                  <AlertTriangle size={15} />
                  <span>{actionError}</span>
                </div>
              )}
              <div className="dialog-actions">
                <button
                  type="button"
                  className="btn btn-secondary"
                  disabled={isSubmitting}
                  onClick={() => {
                    setActionMode(null);
                    setActionText("");
                    setActionError("");
                  }}
                >
                  {tr("Cancel", "ரத்து செய்")}
                </button>
                <button
                  type="button"
                  className={`btn ${actionMode === "revoke" ? "btn-report-red" : actionMode === "action" ? "btn-success" : "btn-primary"}`}
                  disabled={isSubmitting}
                  onClick={() => void submitWorkflowAction()}
                >
                  {isSubmitting
                    ? tr("Saving...", "சேமிக்கப்படுகிறது...")
                    : actionMode === "escalate"
                    ? tr("Confirm Escalate to CSO", "CSO-வுக்கு மேல்முறையீட்டை உறுதி செய்")
                    : actionMode === "action"
                    ? tr("Confirm Report", "அறிக்கையை உறுதி செய்")
                    : tr("Confirm Revoke", "ரத்தை உறுதி செய்")}
                </button>
              </div>
            </div>
          )}
        </div>

        {!actionMode && (canSupervisorEscalate || canCsoAct || canCsoRevoke) && (
          <div className="dialog-actions">
            {canSupervisorEscalate && (
              <button
                type="button"
                className="btn btn-primary"
                onClick={() => {
                  setActionMode("escalate");
                  setActionText("");
                  setActionError("");
                }}
              >
                {tr("ESCALATE TO CSO", "CSO-வுக்கு மேல்முறையீடு செய்")}
              </button>
            )}
            {canCsoAct && (
              <button
                type="button"
                className="btn btn-success"
                onClick={() => {
                  setActionMode("action");
                  setActionText("");
                  setActionError("");
                }}
              >
                {tr("REPORT", "அறிக்கை")}
              </button>
            )}
            {canCsoRevoke && (
              <button
                type="button"
                className="btn btn-report-red"
                onClick={() => {
                  setActionMode("revoke");
                  setActionText("");
                  setActionError("");
                }}
              >
                {tr("REVOKE", "ரத்து செய்")}
              </button>
            )}
          </div>
        )}
      </section>
    </div>
  );
}

export function ReportAlertCard({
  report,
  onOpen,
}: {
  report: SecurityReport;
  onOpen: (report: SecurityReport) => void;
}) {
  const { tr } = useLanguage();
  const isClosed = report.status === "REVOKED" || report.status === "ACTION TAKEN";
  const tone = reportStatusTone(report.status);
  const previewText =
    report.cso_comments?.trim() ||
    report.supervisor_comments?.trim() ||
    report.security_comments?.trim() ||
    report.maintenance_comments?.trim() ||
    tr("Misbehave alert sent to Supervisor", "மேற்பார்வையாளருக்கு அனுப்பப்பட்ட தவறான நடத்தை எச்சரிக்கை");

  return (
    <article
      className={`alert-card misbehave-theme high ${isClosed ? "muted" : "unread"}`}
      onClick={() => onOpen(report)}
      style={{ cursor: "pointer" }}
    >
      <div className="alert-symbol">
        {report.classification === "AUTHORISED" ? <UserCheck size={20} /> : <ShieldAlert size={20} />}
      </div>
      <div className="alert-card-body">
        <div className="alert-heading-row">
          <span>{report.report_id} · {tr("MISBEHAVE ALERT", "தவறான நடத்தை எச்சரிக்கை")} · {report.classification}</span>
        </div>
        <h3>{report.person_name}{report.register_number ? ` (${report.register_number})` : ""}</h3>
        <p>
          <Phone size={11} style={{ verticalAlign: "middle", marginRight: 4 }} />
          {report.mobile_number} · {tr("Reported by", "அறிக்கை அளித்தவர்")}: {report.reported_by_name}
        </p>
        <p className="report-card-comment">"{previewText}"</p>
        <div className="notification-location">
          <MapPin size={12} />{report.location_block}
        </div>
        <div className="alert-meta">
          <b><Clock3 size={11} style={{ verticalAlign: "middle", marginRight: 3 }} />{formatReportTimestamp(report.created_at)}</b>
          <span className={`status ${tone}`}>{report.status}</span>
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              onOpen(report);
            }}
          >
            {tr("Open", "திற")}
          </button>
        </div>
      </div>
    </article>
  );
}

export function ActionReportModal({
  isOpen,
  onClose,
  role,
  initialClassification = "UNAUTHORISED",
  initialPersonName = "",
  initialRegisterNumber = "",
  initialMobileNumber = "",
  defaultLocation = role === "cso" ? "All Institutions" : "Institution B Campus",
  capturedPhoto,
  onSubmitted,
}: {
  isOpen: boolean;
  onClose: () => void;
  role: "cso" | "supervisor";
  initialClassification?: ReportClassification;
  initialPersonName?: string;
  initialRegisterNumber?: string;
  initialMobileNumber?: string;
  defaultLocation?: string;
  capturedPhoto?: string | null;
  onSubmitted?: (report: SecurityReport) => void;
}) {
  const { tr } = useLanguage();
  const [personName, setPersonName] = useState(initialPersonName);
  const [registerNumber, setRegisterNumber] = useState(initialRegisterNumber);
  const [mobileNumber, setMobileNumber] = useState(initialMobileNumber);
  const [locationBlock, setLocationBlock] = useState(defaultLocation);
  const [actionTaken, setActionTaken] = useState("");
  const [submitError, setSubmitError] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [savedReport, setSavedReport] = useState<SecurityReport | null>(null);
  const [submissionId, setSubmissionId] = useState(generateClientSubmissionId);

  useEffect(() => {
    if (!isOpen) return;
    setPersonName(initialPersonName);
    setRegisterNumber(initialRegisterNumber);
    setMobileNumber(initialMobileNumber);
    setLocationBlock(defaultLocation);
    setActionTaken("");
    setSubmitError("");
    setIsSubmitting(false);
    setSavedReport(null);
    setSubmissionId(generateClientSubmissionId());
  }, [isOpen, initialPersonName, initialRegisterNumber, initialMobileNumber, defaultLocation]);

  if (!isOpen) return null;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isSubmitting) return;
    const cleanedAction = actionTaken.trim();
    if (!cleanedAction) {
      setSubmitError(tr("Please enter the report details before submitting.", "சமர்ப்பிக்கும் முன் அறிக்கை விவரங்களை உள்ளிடவும்."));
      return;
    }

    setIsSubmitting(true);
    setSubmitError("");
    try {
      const created = await submitDirectActionReport({
        classification: initialClassification,
        person_name: personName.trim() || "Campus Incident / General",
        register_number: registerNumber.trim() || undefined,
        mobile_number: mobileNumber.trim() || "Not provided",
        location_block: locationBlock.trim() || defaultLocation,
        action_taken: cleanedAction,
        client_submission_id: submissionId,
      });
      setSavedReport(created);
      onSubmitted?.(created);
    } catch (err: any) {
      setSubmitError(err?.message || tr("Failed to store action report.", "நடவடிக்கை அறிக்கையை சேமிக்க முடியவில்லை."));
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="dialog-backdrop report-modal-backdrop" role="presentation" onClick={() => !isSubmitting && onClose()}>
      <section
        className="dialog-card report-modal-card"
        role="dialog"
        aria-modal="true"
        aria-labelledby="action-report-modal-title"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="report-modal-header">
          <div className="report-modal-title-group">
            <span className="report-modal-icon">
              <FileText size={18} />
            </span>
            <div>
              <h3 id="action-report-modal-title">
                {tr("Misbehave", "தவறான நடத்தை")}
              </h3>
              <p>
                {role === "cso"
                  ? tr("CSO Misbehave Record", "CSO தவறான நடத்தை பதிவு")
                  : tr("Campus Supervisor Misbehave Record", "வளாக மேற்பார்வையாளர் தவறான நடத்தை பதிவு")}
              </p>
            </div>
          </div>
          <button
            type="button"
            className="report-modal-close"
            onClick={onClose}
            disabled={isSubmitting}
            aria-label={tr("Close", "மூடு")}
          >
            <X size={18} />
          </button>
        </div>

        {savedReport ? (
          <div className="report-submit-success">
            <div className="report-success-banner">
              <CheckCircle2 size={24} />
              <div>
                <strong>
                  {tr("Misbehave Report Stored", "தவறான நடத்தை அறிக்கை சேமிக்கப்பட்டது")}
                </strong>
                <p>
                  {tr("Your misbehave report has been saved to the system records.", "உங்கள் தவறான நடத்தை அறிக்கை கணினி பதிவுகளில் சேமிக்கப்பட்டது.")}
                </p>
              </div>
            </div>
            <dl className="report-kv-grid">
              <div>
                <dt>{tr("Report ID", "அறிக்கை எண்")}</dt>
                <dd><strong>{savedReport.report_id}</strong></dd>
              </div>
              <div>
                <dt>{tr("Status", "நிலை")}</dt>
                <dd><span className="status green">{savedReport.status}</span></dd>
              </div>
              <div>
                <dt>{tr("Person / Subject", "நபர் / பொருள்")}</dt>
                <dd>{savedReport.person_name}</dd>
              </div>
              <div>
                <dt>{tr("Location", "இடம்")}</dt>
                <dd>{savedReport.location_block}</dd>
              </div>
              <div className="full-span">
                <dt>{tr("Report", "அறிக்கை")}</dt>
                <dd>{savedReport.cso_comments || savedReport.supervisor_comments}</dd>
              </div>
            </dl>
            <div className="dialog-actions">
              <button type="button" className="btn btn-primary" onClick={onClose}>
                {tr("Done", "முடிந்தது")}
              </button>
            </div>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="report-form-body">
            {capturedPhoto && (
              <div style={{ display: "flex", alignItems: "center", gap: "10px", padding: "8px 10px", background: "#f8fafc", border: "1px solid #e2e8f0", borderRadius: "10px" }}>
                <img src={capturedPhoto} alt="Captured" style={{ width: "44px", height: "44px", borderRadius: "8px", objectFit: "cover" }} />
                <div style={{ fontSize: "12px", color: "#334155" }}>
                  <strong style={{ display: "block" }}>{tr("Captured photo attached", "எடுக்கப்பட்ட புகைப்படம் இணைக்கப்பட்டது")}</strong>
                  <span>{initialPersonName || tr("Scanned subject", "ஸ்கேன் செய்யப்பட்ட நபர்")}</span>
                </div>
              </div>
            )}
            <div className="report-fields-stack">
              <label className="field">
                <span>{tr("Person / Subject Name", "நபர் / பொருள் பெயர்")}</span>
                <VoiceCommentField
                  fieldId={`action-report-person-${role}`}
                  as="input"
                  value={personName}
                  onChangeValue={setPersonName}
                  placeholder={tr("Enter name or incident subject (optional)", "பெயர் அல்லது சம்பவ தலைப்பு (விருப்பம்)")}
                />
              </label>
              <div className="two-fields">
                <label className="field">
                  <span>{tr("Register No / ID", "பதிவு எண் / ID")}</span>
                  <VoiceCommentField
                    fieldId={`action-report-register-${role}`}
                    as="input"
                    autoCapitalize="characters"
                    value={registerNumber}
                    onChangeValue={setRegisterNumber}
                    placeholder={tr("Optional", "விருப்பம்")}
                  />
                </label>
                <label className="field">
                  <span>{tr("Location / Gate", "இடம் / வாயில்")}</span>
                  <VoiceCommentField
                    fieldId={`action-report-location-${role}`}
                    as="input"
                    value={locationBlock}
                    onChangeValue={setLocationBlock}
                    placeholder={role === "cso" ? "All Institutions" : "Institution B Campus"}
                  />
                </label>
              </div>
              <label className="field">
                <span>{tr("Report", "அறிக்கை")} *</span>
                <VoiceCommentField
                  fieldId={`action-report-taken-${role}`}
                  rows={4}
                  value={actionTaken}
                  onChangeValue={(val) => {
                    setActionTaken(val);
                    if (val.trim()) setSubmitError("");
                  }}
                  placeholder={tr("Enter the report details...", "அறிக்கை விவரங்களை உள்ளிடவும்...")}
                  required
                />
              </label>
            </div>

            {submitError && (
              <div className="report-error-banner">
                <AlertTriangle size={15} />
                <span>{submitError}</span>
              </div>
            )}

            <div className="dialog-actions">
              <button type="button" className="btn btn-secondary" onClick={onClose} disabled={isSubmitting}>
                {tr("Cancel", "ரத்து செய்")}
              </button>
              <button type="submit" className="btn btn-primary" disabled={isSubmitting}>
                <Send size={15} />
                {isSubmitting
                  ? tr("Submitting...", "சமர்ப்பிக்கப்படுகிறது...")
                  : tr("Submit Misbehave", "தவறான நடத்தையைச் சமர்ப்பி")}
              </button>
            </div>
          </form>
        )}
      </section>
    </div>
  );
}
