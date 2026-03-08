import { HTMLAttributes } from "react";

import { cn } from "@/lib/utils";

export function Card({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cn("panel-surface rounded-[28px] p-5 sm:p-6", className)} {...props} />;
}
