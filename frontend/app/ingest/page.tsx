"use client";

import { ChangeEvent, useState } from "react";
import { FileArchive, UploadCloud } from "lucide-react";

import { PlaceholderCapabilityCard } from "@/components/placeholder-capability-card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";

export default function IngestPage() {
  const [files, setFiles] = useState<File[]>([]);

  const placeholderReport = [
    { table: "products", rowsLoaded: "--", errors: "--" },
    { table: "inventory_snapshot", rowsLoaded: "--", errors: "--" },
    { table: "purchase_orders", rowsLoaded: "--", errors: "--" },
    { table: "sales_transactions", rowsLoaded: "--", errors: "--" }
  ];

  const onFileChange = (event: ChangeEvent<HTMLInputElement>) => {
    setFiles(Array.from(event.target.files ?? []));
  };

  return (
    <div className="space-y-6">
      <Card className="rounded-[28px]">
        <div className="grid gap-6 xl:grid-cols-[1fr_0.9fr]">
          <div className="rounded-[28px] border border-dashed border-slate-300 bg-white/70 p-6">
            <div className="flex items-center gap-3">
              <div className="rounded-3xl bg-chrome-900 p-3 text-white">
                <UploadCloud className="h-5 w-5" />
              </div>
              <div>
                <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Upload area</div>
                <h3 className="mt-2 text-2xl font-semibold text-slate-900">ZIP or CSV ingest payload</h3>
              </div>
            </div>

            <p className="mt-4 text-sm leading-6 text-slate-600">
              Select one ZIP bundle or multiple CSV files now. Submission remains disabled because the current backend does not expose an ingestion endpoint.
            </p>

            <label className="mt-6 flex cursor-pointer flex-col items-center justify-center rounded-[28px] border border-dashed border-slate-300 bg-slate-50 px-6 py-12 text-center">
              <FileArchive className="h-10 w-10 text-slate-500" />
              <div className="mt-4 text-lg font-semibold text-slate-900">Choose ZIP or CSV files</div>
              <div className="mt-2 text-sm text-slate-600">Accepted for planned flow: .zip, .csv</div>
              <input type="file" accept=".zip,.csv" multiple className="hidden" onChange={onFileChange} />
            </label>

            <div className="mt-6 flex flex-wrap items-center gap-3">
              <Button disabled>Upload to backend</Button>
              <Badge className="border-amber-200 bg-amber-100 text-amber-800">Waiting for /api/ingest</Badge>
            </div>
          </div>

          <div className="rounded-[28px] border border-black/5 bg-white/70 p-6">
            <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Selected files</div>
            <div className="mt-4 space-y-3">
              {files.length === 0 ? (
                <div className="rounded-3xl border border-dashed border-slate-200 px-4 py-5 text-sm text-slate-500">
                  No files selected yet.
                </div>
              ) : (
                files.map((file) => (
                  <div key={`${file.name}-${file.size}`} className="rounded-3xl border border-black/5 bg-slate-50 px-4 py-4 text-sm">
                    <div className="font-semibold text-slate-900">{file.name}</div>
                    <div className="mt-1 text-slate-500">{Math.ceil(file.size / 1024)} KB</div>
                  </div>
                ))
              )}
            </div>
          </div>
        </div>
      </Card>

      <Card className="rounded-[28px]">
        <div className="text-xs uppercase tracking-[0.24em] text-slate-500">Expected import report</div>
        <h3 className="mt-2 text-2xl font-semibold text-slate-900">Run summary placeholder</h3>
        <p className="mt-2 text-sm leading-6 text-slate-600">
          Once the backend exists, this table should show <span className="font-semibold text-slate-900">run_id</span>,
          timestamp, rows loaded, and per-table errors.
        </p>

        <div className="mt-6 overflow-x-auto">
          <table className="min-w-full text-left text-sm">
            <thead className="text-xs uppercase tracking-[0.2em] text-slate-500">
              <tr>
                <th className="px-4 py-3">Table</th>
                <th className="px-4 py-3">Rows loaded</th>
                <th className="px-4 py-3">Errors</th>
              </tr>
            </thead>
            <tbody>
              {placeholderReport.map((row) => (
                <tr key={row.table} className="border-t border-black/5">
                  <td className="px-4 py-3 font-semibold text-slate-900">{row.table}</td>
                  <td className="px-4 py-3 text-slate-600">{row.rowsLoaded}</td>
                  <td className="px-4 py-3 text-slate-600">{row.errors}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Card>

      <PlaceholderCapabilityCard
        title="Backend ingest contract"
        description="The UI is ready for file selection and import reporting, but the actual upload flow must wait for multipart ingestion endpoints and run history retrieval."
        requiredEndpoint="POST /api/ingest and GET /api/ingest/runs"
      />
    </div>
  );
}
