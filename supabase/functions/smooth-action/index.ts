import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const roles = ["consultant", "accountant", "company_admin", "observer", "hr", "institution_reviewer"] as const;
type Role = typeof roles[number];

const actions: Record<string, Role> = {
  create_consultant: "consultant",
  create_accountant: "accountant",
  create_company_admin: "company_admin",
  create_observer: "observer",
  create_hr: "hr",
  create_institution_reviewer: "institution_reviewer",
};

const activationActions: Record<string, Role> = {
  activate_invited_consultant: "consultant",
  activate_invited_accountant: "accountant",
  activate_invited_company_admin: "company_admin",
  activate_invited_observer: "observer",
  activate_invited_hr: "hr",
  activate_invited_institution_reviewer: "institution_reviewer",
};

const inviteRedirect = Deno.env.get("WEB_INVITE_REDIRECT") ??
  "https://elias79b.github.io/trazyar/auth/invite";
const webOrigin = new URL(inviteRedirect).origin;

function isAllowedOrigin(origin: string): boolean {
  if (origin === webOrigin) return true;
  try {
    const url = new URL(origin);
    return url.protocol === "http:" &&
      ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname);
  } catch {
    return false;
  }
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  const headers = new Headers({
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Content-Type": "application/json; charset=utf-8",
    "Vary": "Origin",
    "Cache-Control": "no-store",
  });
  if (origin && isAllowedOrigin(origin)) headers.set("Access-Control-Allow-Origin", origin);

  const reply = (data: unknown, status: number) =>
    new Response(JSON.stringify(data), { status, headers });
  const fail = (error: string, status: number) => reply({ success: false, error }, status);

  if (origin && !isAllowedOrigin(origin)) return fail("مبدأ درخواست مجاز نیست.", 403);
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (req.method !== "POST") return fail("روش درخواست مجاز نیست.", 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) return fail("تنظیمات سرور ناقص است.", 500);

    const authorization = req.headers.get("Authorization");
    if (!authorization) return fail("ابتدا وارد حساب شوید.", 401);

    const auth = { autoRefreshToken: false, persistSession: false };
    const userClient = createClient(url, anonKey, {
      auth, global: { headers: { Authorization: authorization } },
    });
    const { data: session, error: sessionError } = await userClient.auth.getUser();
    if (sessionError || !session.user) return fail("نشست کاربر معتبر نیست.", 401);

    let body: Record<string, unknown>;
    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return fail("محتوای درخواست معتبر نیست.", 400);
      }
      body = parsed;
    } catch {
      return fail("محتوای درخواست معتبر نیست.", 400);
    }
    const action = String(body.action ?? "create_consultant").trim();

    // پذیرش دعوت با هویت خود حساب انجام می‌شود و عضویت در همان تراکنش فعال می‌شود.
    if (Object.hasOwn(activationActions, action)) {
      const role = activationActions[action];
      const { data: activated, error } = await userClient.rpc("accept_my_workspace_invitation", {
        p_role: role,
      });
      if (error) return fail("دعوت معتبر نیست یا عضویت شرکت فعال نشد.", 403);
      return reply({
        success: true,
        alreadyActive: !activated,
        userId: session.user.id,
        email: session.user.email,
        role,
        message: "حساب کاربری فعال شد.",
      }, 200);
    }

    if (!Object.hasOwn(actions, action)) return fail("عملیات درخواست‌شده معتبر نیست.", 400);
    const role = actions[action];
    const admin = createClient(url, serviceKey, { auth });
    const { data: actor, error: actorError } = await admin.from("users")
      .select("role, is_active").eq("id", session.user.id).maybeSingle();
    if (actorError) return fail("بررسی مجوز انجام نشد.", 500);
    if (!actor?.is_active || actor.role !== "owner") {
      return fail("ایجاد دعوت فقط برای مالک فعال مجاز است.", 403);
    }

    const fullName = typeof body.fullName === "string" ? body.fullName.trim() : "";
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const mobile = typeof body.phone === "string" ? body.phone.trim() : "";
    const companyIds = Array.isArray(body.companyIds)
      ? [...new Set(body.companyIds.map(String))] : [];
    const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

    if (!fullName || fullName.length > 100 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      email.length > 254 || mobile.length > 30 || body.role !== role ||
      companyIds.length < 1 || companyIds.length > 100 ||
      (role !== "consultant" && companyIds.length !== 1) ||
      companyIds.some((id) => !uuid.test(id))) {
      return fail("نام، ایمیل، نقش یا شرکت‌های دعوت معتبر نیستند.", 400);
    }

    const [existing, companies] = await Promise.all([
      admin.from("users").select("id").eq("email", email).limit(1).maybeSingle(),
      admin.from("companies").select("id, name").in("id", companyIds).eq("is_active", true),
    ]);
    if (existing.error || companies.error) return fail("اطلاعات دعوت بررسی نشد.", 500);
    if (existing.data) return fail("این ایمیل قبلاً در سامانه ثبت شده است.", 409);
    if (companies.data.length !== companyIds.length) return fail("شرکت فعال پیدا نشد.", 400);

    const { data: invitation, error: inviteError } = await admin.auth.admin.inviteUserByEmail(
      email, { data: { full_name: fullName, role }, redirectTo: inviteRedirect },
    );
    if (inviteError || !invitation.user) {
      return fail("ارسال دعوت انجام نشد. ایمیل و تنظیمات ارسال را بررسی کنید.", 409);
    }

    // در شکست ثبت عضویت، کاربر تازه‌ساختهٔ Auth هم جمع‌آوری می‌شود.
    const userId = invitation.user.id;
    const { error: saveError } = await admin.rpc("store_workspace_invitation", {
      p_actor_id: session.user.id,
      p_user_id: userId,
      p_full_name: fullName,
      p_email: email,
      p_mobile: mobile,
      p_role: role,
      p_company_ids: companyIds,
    });
    if (saveError) {
      const { error: cleanupError } = await admin.auth.admin.deleteUser(userId);
      console.error("invite_profile_write", saveError.code, cleanupError?.code ?? "");
      return fail("پروفایل و عضویت دعوت ثبت نشد.", 500);
    }

    return reply({
      success: true, userId, email, role, companyIds,
      companyId: role === "consultant" ? undefined : companies.data[0].id,
      companyName: role === "consultant" ? undefined : companies.data[0].name,
      message: "دعوت‌نامه ارسال شد.",
    }, 200);
  } catch {
    return fail("پردازش درخواست به پایان نرسید.", 500);
  }
});
