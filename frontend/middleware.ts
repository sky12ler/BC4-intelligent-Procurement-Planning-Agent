import type { NextRequest } from "next/server";
import { NextResponse } from "next/server";

import { MANAGER_SESSION_COOKIE } from "./lib/config";

export function middleware(request: NextRequest) {
  const session = request.cookies.get(MANAGER_SESSION_COOKIE)?.value;

  if (session === "approved") {
    return NextResponse.next();
  }

  const loginUrl = new URL("/login", request.url);
  loginUrl.searchParams.set("redirect", request.nextUrl.pathname);
  return NextResponse.redirect(loginUrl);
}

export const config = {
  matcher: ["/approver/:path*"]
};
