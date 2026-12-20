import { useTranslation } from "react-i18next";

export default function Footer({
  platformName,
  licenseNumber,
  licenseName,
  licenseLink,
  onShowLegalDoc,
  onContactAdmin,
}) {
  const { t } = useTranslation();

  return (
    <div
      className="app-footer"
      style={{
        textAlign: "center",
        padding: "30px 0",
        marginTop: "50px",
        borderTop: "2px solid #e2e8f0",
        color: "#64748b",
        fontSize: "0.9rem",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        gap: "15px",
      }}
    >
      <style>{`
        .footer-verification-title { display: flex; align-items: center; gap: 8px; }
        .footer-verification-details { display: none; }
        .footer-legal-lines { display: flex; flex-direction: column; align-items: center; gap: 6px; font-weight: bold; }
        .footer-legal-lines p { margin: 0; }
        .footer-links { display: flex; justify-content: center; gap: 10px 20px; flex-wrap: wrap; }
        @media (max-width: 640px) {
          .app-footer { padding: 22px 10px !important; margin-top: 24px !important; gap: 12px !important; font-size: 0.85rem !important; }
          .footer-verification-card { width: 100%; box-sizing: border-box; display: flex !important; flex-direction: column; align-items: center; gap: 10px !important; padding: 14px 12px !important; text-align: center; }
          .footer-verification-title { justify-content: center; flex-wrap: wrap; font-size: 0.95rem; }
          .footer-verification-details { display: flex; flex-direction: column; gap: 4px; color: #475569; font-size: 0.82rem; line-height: 1.5; }
          .footer-verification-number { display: inline-block !important; padding: 6px 12px !important; border: 1px solid #bbf7d0; border-radius: 999px; background: #dcfce7; color: #166534 !important; font-size: 0.95rem !important; }
          .footer-legal-lines { width: 100%; gap: 7px; font-size: 0.82rem; line-height: 1.5; }
          .footer-links { width: 100%; box-sizing: border-box; gap: 8px 12px !important; padding: 12px !important; }
          .footer-contact-button { padding: 8px 12px !important; border-radius: 12px !important; background: #ede9fe !important; color: #6d28d9 !important; box-shadow: 0 2px 8px rgba(109, 40, 217, 0.12); }
        }
      `}</style>

      {licenseNumber && (
        <div
          className="footer-verification-card"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: "8px",
            background: "#f8fafc",
            border: "1px solid #cbd5e1",
            padding: "10px 25px",
            borderRadius: "16px",
            boxShadow: "0 4px 10px rgba(0,0,0,0.03)",
          }}
        >
          <div className="footer-verification-title">
            <span style={{ fontSize: "1.3rem" }}>✅</span>
            <span style={{ fontWeight: "bold", color: "#334155" }}>
              {licenseName ||
                t("verified_by_authorities", "موثق من الجهات الرسمية")}
            </span>
          </div>
          <div className="footer-verification-details">
            <span>السجل التجاري</span>
            <span>{t("verified_by_authorities", "موثق من الجهات الرسمية")}</span>
          </div>
          <a
            className="footer-verification-number"
            href={licenseLink || "#"}
            target="_blank"
            rel="noreferrer"
            style={{
              color: "#10b981",
              textDecoration: "none",
              fontWeight: "900",
              fontSize: "1.2rem",
              direction: "ltr",
              display: "inline-block",
            }}
          >
            {licenseNumber}
          </a>
        </div>
      )}
      <div className="footer-legal-lines">
        <p>
          © {new Date().getFullYear()} {platformName} —{" "}
          {t("all_rights_reserved", "جميع الحقوق محفوظة")}
        </p>
        <p>
          ترخيص العمل الحر: <span dir="ltr">FL-822660150</span>
        </p>
        <p>
          البريد الإلكتروني: <span dir="ltr">bookonmap@hotmail.com</span>
        </p>
      </div>
      <div
        className="footer-links"
        style={{
          display: "flex",
          justifyContent: "center",
          gap: "20px",
          flexWrap: "wrap",
          backgroundColor: "#f8fafc",
          padding: "12px 25px",
          borderRadius: "20px",
          border: "1px solid #f1f5f9",
        }}
      >
        <span
          onClick={() => onShowLegalDoc("terms")}
          style={{
            cursor: "pointer",
            color: "#4f46e5",
            fontWeight: "bold",
            transition: "0.2s",
          }}
          onMouseOver={(e) => (e.currentTarget.style.color = "#312e81")}
          onMouseOut={(e) => (e.currentTarget.style.color = "#4f46e5")}
        >
          {t("terms_of_use", "شروط الاستخدام")}
        </span>
        <span
          onClick={() => onShowLegalDoc("privacy")}
          style={{
            cursor: "pointer",
            color: "#4f46e5",
            fontWeight: "bold",
            transition: "0.2s",
          }}
          onMouseOver={(e) => (e.currentTarget.style.color = "#312e81")}
          onMouseOut={(e) => (e.currentTarget.style.color = "#4f46e5")}
        >
          {t("privacy_policy", "سياسة الخصوصية")}
        </span>
        <span
          onClick={() => onShowLegalDoc("refund")}
          style={{
            cursor: "pointer",
            color: "#4f46e5",
            fontWeight: "bold",
            transition: "0.2s",
          }}
          onMouseOver={(e) => (e.currentTarget.style.color = "#312e81")}
          onMouseOut={(e) => (e.currentTarget.style.color = "#4f46e5")}
        >
          {t("refund_policies", "سياسات الدفع والاسترجاع")}
        </span>
        <button
          type="button"
          className="footer-contact-button"
          onClick={onContactAdmin}
          style={{
            cursor: "pointer",
            color: "#6d28d9",
            fontWeight: "bold",
            display: "flex",
            alignItems: "center",
            gap: "0",
            transition: "0.2s",
            background: "#ede9fe",
            border: "none",
            borderRadius: "12px",
            padding: "8px 12px",
          }}
          onMouseOver={(e) =>
            (e.currentTarget.style.transform = "scale(1.05)")
          }
          onMouseOut={(e) => (e.currentTarget.style.transform = "scale(1)")}
        >
          {t("contact_admin_footer", "تواصل مع الإدارة")}
        </button>
      </div>
    </div>
  );
}
