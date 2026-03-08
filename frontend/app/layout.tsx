import type { Metadata } from "next";
import { ReactNode } from "react";

import { AppChrome } from "@/components/app-chrome";
import { Providers } from "@/app/providers";
import "@/app/globals.css";

export const metadata: Metadata = {
  title: "Decision Cockpit",
  description: "BC4 procurement dashboard for alerts, metrics, approvals, and AI-guided actions."
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body>
        <Providers>
          <AppChrome>{children}</AppChrome>
        </Providers>
      </body>
    </html>
  );
}
