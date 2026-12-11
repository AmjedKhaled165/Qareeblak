"use client";

import { useState, useEffect, Suspense } from "react";
import { usePathname } from "next/navigation";
import AdminSidebar from "@/components/admin/AdminSidebar";
import { Search, Bell, Menu, ShieldCheck, Key, AlertCircle, Loader2, Eye, EyeOff, ShieldAlert } from "lucide-react";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { apiCall, authApi } from "@/lib/api";

// In-memory cache for verified admin session across client-side SPA transitions.
// Cleared on page reload (null -> triggers GET /api/auth/me) and on logout/401.
let verifiedAdminSession: any | null = null;

export default function AdminLayout({ children }: { children: React.ReactNode }) {
    const pathname = usePathname();
    const [sidebarOpen, setSidebarOpen] = useState(false);
    const [globalSearch, setGlobalSearch] = useState("");
    const [user, setUser] = useState<any>(() => verifiedAdminSession);
    const [isAuthenticated, setIsAuthenticated] = useState<boolean | null>(() => (verifiedAdminSession ? true : null));

    // Security Gate State
    const [identifier, setIdentifier] = useState("");
    const [password, setPassword] = useState("");
    const [showPassword, setShowPassword] = useState(false);
    const [authLoading, setAuthLoading] = useState(false);
    const [authError, setAuthError] = useState<string | null>(null);
    const [failedAttempts, setFailedAttempts] = useState(0);
    const [lockoutTimer, setLockoutTimer] = useState(0);

    useEffect(() => {
        checkAdminAuth();
    }, []);

    useEffect(() => {
        let timer: any;
        if (lockoutTimer > 0) {
            timer = setInterval(() => setLockoutTimer(t => t - 1), 1000);
        }
        return () => clearInterval(timer);
    }, [lockoutTimer]);

    const checkAdminAuth = async () => {
        const adminRoles = ["admin", "owner"];
        try {
            // Fail-closed server-side verification (uses both Bearer token and HttpOnly cookies)
            const res = await apiCall<any>("/auth/me");
            // /api/auth/me returns the user object directly, while some wrappers nest under { user }
            const verifiedUser = res?.user ?? (res?.id ? res : null);
            const role = String(verifiedUser?.user_type || verifiedUser?.type || "").toLowerCase();

            if (verifiedUser && adminRoles.includes(role)) {
                verifiedAdminSession = verifiedUser;
                localStorage.setItem("user", JSON.stringify(verifiedUser));
                localStorage.setItem("qareeblak_cookie_session", "true");
                setUser(verifiedUser);
                setIsAuthenticated(true);
                setAuthError(null);
            } else {
                verifiedAdminSession = null;
                localStorage.removeItem("qareeblak_token");
                localStorage.removeItem("qareeblak_cookie_session");
                localStorage.removeItem("user");
                setUser(null);
                setIsAuthenticated(false);
                if (verifiedUser) {
                    setAuthError("رفض السيرفر الجلسة: الحساب لا يملك صلاحيات مسؤول النظام.");
                }
            }
        } catch (err: any) {
            verifiedAdminSession = null;
            const msg = String(err?.message || "").toLowerCase();
            if (msg.includes("401") || msg.includes("403") || msg.includes("unauthorized") || msg.includes("تفويض")) {
                localStorage.removeItem("qareeblak_token");
                localStorage.removeItem("qareeblak_cookie_session");
                localStorage.removeItem("user");
            }
            setUser(null);
            setIsAuthenticated(false);
        }
    };

    const handleAdminLogin = async (e: React.FormEvent) => {
        e.preventDefault();
        if (lockoutTimer > 0) return;

        setAuthLoading(true);
        setAuthError(null);

        try {
            const res = await apiCall<{ success: boolean; token?: string; user?: any; data?: { token?: string; user?: any }; error?: string }>("/auth/login", {
                method: "POST",
                body: JSON.stringify({ identifier, password }),
            });

            const loggedInUser = res?.user ?? res?.data?.user;
            const issuedToken = res?.token ?? res?.data?.token;
            const role = String(loggedInUser?.user_type || loggedInUser?.type || "").toLowerCase();
            const adminRoles = ["admin", "owner"];

            if (res.success && loggedInUser) {
                if (adminRoles.includes(role)) {
                    if (issuedToken) {
                        localStorage.setItem("qareeblak_token", issuedToken);
                    }
                    localStorage.setItem("qareeblak_cookie_session", "true");
                    localStorage.setItem("user", JSON.stringify(loggedInUser));
                    verifiedAdminSession = loggedInUser;
                    setUser(loggedInUser);
                    setIsAuthenticated(true);
                    setFailedAttempts(0);
                } else {
                    setAuthError("تم تسجيل الدخول، ولكن الحساب لا يمتلك صلاحيات مسؤول النظام.");
                }
            } else {
                const newAttempts = failedAttempts + 1;
                setFailedAttempts(newAttempts);
                if (newAttempts >= 3) {
                    setLockoutTimer(30);
                    setAuthError("❌ تم تجاوز عدد المحاولات الخاطئة (3 محاولات). تم قفل الدخول مؤقتاً لحماية النظام.");
                } else {
                    setAuthError(res.error || `بيانات الدخول غير صحيحة (محاولة ${newAttempts} من 3).`);
                }
            }
        } catch (err: any) {
            setAuthError(err.message || "فشل الاتصال بخادم الأمان.");
        } finally {
            setAuthLoading(false);
        }
    };

    const handleAdminLogout = () => {
        verifiedAdminSession = null;
        setUser(null);
        setIsAuthenticated(false);
        authApi.logout();
    };

    // 🔒 Security Gate Screen if not authenticated
    if (isAuthenticated === false) {
        return (
            <div className="min-h-screen flex items-center justify-center bg-slate-950 p-4 font-cairo" dir="rtl">
                <div className="w-full max-w-md bg-slate-900 border border-slate-800 rounded-3xl p-8 shadow-2xl space-y-6">
                    <div className="text-center space-y-2">
                        <div className="w-16 h-16 bg-red-600/20 border border-red-500/30 rounded-2xl flex items-center justify-center mx-auto text-red-400">
                            <ShieldAlert className="w-8 h-8" />
                        </div>
                        <h1 className="text-2xl font-black text-white font-cairo">بوابة أمان وحماية مسؤول النظام</h1>
                        <p className="text-xs text-slate-400 font-cairo">منع تام للوصول غير المصرح به - حماية جدارية مشفرة (God Mode Fortified)</p>
                    </div>

                    {authError && (
                        <div className="p-4 bg-red-500/10 border border-red-500/20 rounded-2xl flex items-center gap-3 text-red-400 text-xs font-bold">
                            <AlertCircle className="w-5 h-5 shrink-0" />
                            <p>{authError}</p>
                        </div>
                    )}

                    <form onSubmit={handleAdminLogin} className="space-y-4">
                        <div>
                            <label className="text-xs font-bold text-slate-300 mb-1.5 block">الاسم أو البريد الإلكتروني للمسؤول</label>
                            <Input
                                type="text"
                                required
                                disabled={lockoutTimer > 0}
                                placeholder="admin@qareeblak.com"
                                value={identifier}
                                onChange={(e) => setIdentifier(e.target.value)}
                                className="bg-slate-800 border-slate-700 text-white rounded-xl h-11 text-sm font-mono dir-ltr text-right"
                            />
                        </div>

                        <div>
                            <label className="text-xs font-bold text-slate-300 mb-1.5 block">كلمة المرور المشفرة</label>
                            <div className="relative">
                                <Input
                                    type={showPassword ? "text" : "password"}
                                    required
                                    disabled={lockoutTimer > 0}
                                    placeholder="••••••••"
                                    value={password}
                                    onChange={(e) => setPassword(e.target.value)}
                                    className="bg-slate-800 border-slate-700 text-white rounded-xl h-11 text-sm font-mono pl-10 dir-ltr text-right"
                                />
                                <button
                                    type="button"
                                    onClick={() => setShowPassword(!showPassword)}
                                    className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-white"
                                >
                                    {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                                </button>
                            </div>
                        </div>

                        <Button
                            type="submit"
                            disabled={authLoading || lockoutTimer > 0}
                            className="w-full h-11 bg-indigo-600 hover:bg-indigo-700 text-white font-bold rounded-xl font-cairo text-sm gap-2 disabled:opacity-50"
                        >
                            {authLoading ? (
                                <Loader2 className="w-5 h-5 animate-spin" />
                            ) : lockoutTimer > 0 ? (
                                `مغلق مؤقتاً (${lockoutTimer} ثانية)`
                            ) : (
                                <>
                                    <Key className="w-5 h-5" />
                                    تسجيل الدخول والتحقق الآمن
                                </>
                            )}
                        </Button>
                    </form>

                    <div className="pt-4 border-t border-slate-800 text-center">
                        <div className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-slate-800/80 border border-slate-700 text-[10px] text-slate-400 font-mono">
                            <ShieldCheck className="w-3.5 h-3.5 text-green-400" />
                            ZERO TRUST ADMIN ARCHITECTURE — PROTECTED
                        </div>
                    </div>
                </div>
            </div>
        );
    }

    if (isAuthenticated === null) {
        return (
            <div className="flex items-center justify-center min-h-screen bg-slate-950">
                <div className="w-8 h-8 border-4 border-indigo-500 border-t-transparent rounded-full animate-spin" />
            </div>
        );
    }

    return (
        <div className="flex h-screen overflow-hidden bg-slate-50 dark:bg-slate-950" dir="rtl">
            {/* Desktop Sidebar */}
            <div className="hidden lg:flex lg:flex-shrink-0">
                <AdminSidebar currentPath={pathname} onLogout={handleAdminLogout} />
            </div>

            {/* Mobile Sidebar Overlay */}
            {sidebarOpen && (
                <div className="fixed inset-0 z-50 lg:hidden">
                    <div className="absolute inset-0 bg-black/60 backdrop-blur-sm" onClick={() => setSidebarOpen(false)} />
                    <div className="absolute inset-y-0 right-0 w-72">
                        <AdminSidebar
                            currentPath={pathname}
                            onNavigate={() => setSidebarOpen(false)}
                            onLogout={handleAdminLogout}
                        />
                    </div>
                </div>
            )}

            {/* Main Content Area */}
            <div className="flex-1 flex flex-col min-w-0 overflow-hidden">
                {/* Top Bar */}
                <header className="h-16 flex items-center gap-4 border-b border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900 px-4 lg:px-6 shrink-0">
                    <button
                        title="فتح القائمة"
                        onClick={() => setSidebarOpen(!sidebarOpen)}
                        className="lg:hidden p-2 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-800 transition-colors"
                    >
                        <Menu className="w-5 h-5 text-slate-600 dark:text-slate-300" />
                    </button>

                    <div className="relative flex-1 max-w-xl">
                        <Search className="absolute right-3 top-1/2 -translate-y-1/2 w-4 h-4 text-slate-400" />
                        <Input
                            type="text"
                            placeholder="بحث شامل... (طلبات، مستخدمين، منتجات)"
                            value={globalSearch}
                            onChange={(e) => setGlobalSearch(e.target.value)}
                            className="pr-10 h-10 bg-slate-50 dark:bg-slate-800 border-slate-200 dark:border-slate-700 rounded-xl text-sm"
                        />
                    </div>

                    <div className="flex items-center gap-3">
                        <span className="hidden md:inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-emerald-500/10 border border-emerald-500/20 text-emerald-500 text-xs font-bold font-cairo">
                            <ShieldCheck className="w-3.5 h-3.5" />
                            جلسة مشفرة ومحمية
                        </span>

                        <button title="الإشعارات" className="relative p-2 rounded-lg hover:bg-slate-100 dark:hover:bg-slate-800 transition-colors">
                            <Bell className="w-5 h-5 text-slate-600 dark:text-slate-300" />
                            <span className="absolute top-1 right-1 w-2 h-2 bg-red-500 rounded-full" />
                        </button>
                        <div className="hidden sm:flex items-center gap-2 border-r border-slate-200 dark:border-slate-700 pr-3">
                            <div className="w-8 h-8 rounded-full bg-indigo-600 flex items-center justify-center text-white text-sm font-bold">
                                {user?.name?.[0] || "A"}
                            </div>
                            <div className="text-right">
                                <p className="text-sm font-semibold text-slate-800 dark:text-white leading-tight">{user?.name || "المسؤول"}</p>
                                <p className="text-xs text-slate-500 dark:text-slate-400">
                                    {user?.user_type === "owner" ? "مالك النظام" : "مسؤول"}
                                </p>
                            </div>
                        </div>
                    </div>
                </header>

                <main className="flex-1 overflow-y-auto p-4 lg:p-6">
                    <Suspense
                        fallback={
                            <div className="flex items-center justify-center p-12 text-slate-500 font-cairo">
                                جاري تحميل الصفحة...
                            </div>
                        }
                    >
                        {children}
                    </Suspense>
                </main>
            </div>
        </div>
    );
}
