"use client";

import { FormEvent, Suspense, useEffect, useState } from "react";
import { useSearchParams } from "next/navigation";
import { ShieldCheck } from "lucide-react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { MANAGER_SESSION_COOKIE, publicConfig } from "@/lib/config";

export default function LoginPage() {
  return (
    <Suspense fallback={<LoginCard redirectTarget="/approver" />}>
      <LoginPageContent />
    </Suspense>
  );
}

function LoginPageContent() {
  const searchParams = useSearchParams();
  const redirectTarget = searchParams.get("redirect") ?? "/approver";

  return <LoginCard redirectTarget={redirectTarget} />;
}

function LoginCard({ redirectTarget }: { redirectTarget: string }) {
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [isSubmitting, setIsSubmitting] = useState(false);

  useEffect(() => {
    if (document.cookie.includes(`${MANAGER_SESSION_COOKIE}=approved`)) {
      window.location.assign(redirectTarget);
    }
  }, [redirectTarget]);

  const handleSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    setIsSubmitting(true);

    if (username !== publicConfig.managerUser || password !== publicConfig.managerPass) {
      toast.error("Invalid manager credentials", {
        description: "Check NEXT_PUBLIC_MANAGER_USER and NEXT_PUBLIC_MANAGER_PASS in your local environment."
      });
      setIsSubmitting(false);
      return;
    }

    document.cookie = `${MANAGER_SESSION_COOKIE}=approved; path=/; max-age=28800; SameSite=Lax`;

    if (!document.cookie.includes(`${MANAGER_SESSION_COOKIE}=approved`)) {
      toast.error("Cookie write failed", {
        description: "The manager session cookie was not written, so the approver page will stay locked."
      });
      setIsSubmitting(false);
      return;
    }

    toast.success("Manager access granted", {
      description: "Approver cockpit unlocked for this browser session."
    });
    window.location.assign(redirectTarget);
  };

  return (
    <Card className="panel-strong w-full max-w-lg rounded-[32px] px-6 py-8 sm:px-8">
      <div className="flex items-center gap-3">
        <div className="rounded-3xl bg-chrome-900 p-3 text-white">
          <ShieldCheck className="h-6 w-6" />
        </div>
        <div>
          <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Demo manager gate</div>
          <h1 className="mt-2 text-3xl font-semibold text-slate-900">Approver Login</h1>
        </div>
      </div>

      <p className="mt-5 text-sm leading-6 text-slate-600">
        This is a lightweight hackathon access gate. Credentials are controlled by public env vars and should not be treated as a production auth system.
      </p>

      <form onSubmit={handleSubmit} className="mt-8 space-y-5">
        <label className="block">
          <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Username</div>
          <Input value={username} onChange={(event) => setUsername(event.target.value)} placeholder="manager" />
        </label>
        <label className="block">
          <div className="mb-2 text-xs uppercase tracking-[0.2em] text-slate-500">Password</div>
          <Input
            type="password"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            placeholder="123456"
          />
        </label>

        <Button type="submit" className="w-full" disabled={isSubmitting}>
          {isSubmitting ? "Signing in..." : "Sign in as manager"}
        </Button>
      </form>

      <div className="mt-6 rounded-3xl bg-slate-50 px-4 py-4 text-sm text-slate-600">
        Redirect target: <span className="font-semibold text-slate-900">{redirectTarget}</span>
      </div>
    </Card>
  );
}
