"use client";

import type { ReactNode } from "react";

export function MarkdownContent({
  content,
  className = "space-y-3",
  paragraphClassName = "whitespace-pre-wrap text-slate-700",
  fallbackClassName = "whitespace-pre-wrap text-slate-700"
}: {
  content: string;
  className?: string;
  paragraphClassName?: string;
  fallbackClassName?: string;
}) {
  return <div className={className}>{renderMarkdownBlocks(content, paragraphClassName, fallbackClassName)}</div>;
}

function renderMarkdownBlocks(content: string, paragraphClassName: string, fallbackClassName: string) {
  const normalized = preprocessMarkdown(content);
  const lines = normalized.split("\n");
  const blocks: ReactNode[] = [];

  for (let index = 0; index < lines.length; ) {
    const current = lines[index]?.trim();

    if (!current) {
      index += 1;
      continue;
    }

    const headingMatch = current.match(/^(#{1,6})\s+(.*)$/);
    if (headingMatch) {
      const level = headingMatch[1].length;
      blocks.push(
        <div
          key={`heading-${index}`}
          className={`font-semibold text-slate-900 ${
            level === 1 ? "text-xl" : level === 2 ? "text-lg" : "text-base"
          }`}
        >
          {renderInlineMarkdown(headingMatch[2])}
        </div>
      );
      index += 1;
      continue;
    }

    if (/^[-*]\s+/.test(current)) {
      const items: string[] = [];
      while (index < lines.length) {
        const candidate = lines[index]?.trim();
        if (!candidate || !/^[-*]\s+/.test(candidate)) {
          break;
        }
        items.push(candidate.replace(/^[-*]\s+/, ""));
        index += 1;
      }

      blocks.push(
        <ul key={`ul-${index}`} className="list-disc space-y-2 pl-5 text-slate-700">
          {items.map((item, itemIndex) => (
            <li key={`${itemIndex}-${item}`}>{renderInlineMarkdown(item)}</li>
          ))}
        </ul>
      );
      continue;
    }

    if (/^\d+\.\s+/.test(current)) {
      const items: string[] = [];
      while (index < lines.length) {
        const candidate = lines[index]?.trim();
        if (!candidate || !/^\d+\.\s+/.test(candidate)) {
          break;
        }
        items.push(candidate.replace(/^\d+\.\s+/, ""));
        index += 1;
      }

      blocks.push(
        <ol key={`ol-${index}`} className="list-decimal space-y-2 pl-5 text-slate-700">
          {items.map((item, itemIndex) => (
            <li key={`${itemIndex}-${item}`}>{renderInlineMarkdown(item)}</li>
          ))}
        </ol>
      );
      continue;
    }

    const paragraphLines = [current];
    index += 1;

    while (index < lines.length) {
      const candidate = lines[index]?.trim();
      if (!candidate) {
        index += 1;
        break;
      }

      if (/^(#{1,6})\s+/.test(candidate) || /^[-*]\s+/.test(candidate) || /^\d+\.\s+/.test(candidate)) {
        break;
      }

      paragraphLines.push(candidate);
      index += 1;
    }

    blocks.push(
      <p key={`p-${index}`} className={paragraphClassName}>
        {renderInlineMarkdown(paragraphLines.join(" "))}
      </p>
    );
  }

  return blocks.length ? blocks : <div className={fallbackClassName}>{content}</div>;
}

function preprocessMarkdown(content: string) {
  return content
    .replace(/\r\n/g, "\n")
    .replace(/([^\n])\s+(#{1,6}\s)/g, "$1\n\n$2")
    .replace(/([^\n])\s+(-\s+)/g, "$1\n$2")
    .replace(/([^\n])\s+(\d+\.\s+)/g, "$1\n$2");
}

function renderInlineMarkdown(content: string) {
  const nodes: ReactNode[] = [];
  const tokenRegex = /(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)/g;
  let lastIndex = 0;
  let key = 0;

  for (const match of content.matchAll(tokenRegex)) {
    const token = match[0];
    const index = match.index ?? 0;

    if (index > lastIndex) {
      nodes.push(content.slice(lastIndex, index));
    }

    if (token.startsWith("**") && token.endsWith("**")) {
      nodes.push(
        <strong key={`strong-${key}`} className="font-semibold text-slate-900">
          {token.slice(2, -2)}
        </strong>
      );
    } else if (token.startsWith("`") && token.endsWith("`")) {
      nodes.push(
        <code key={`code-${key}`} className="rounded-md bg-slate-100 px-1.5 py-0.5 text-[0.9em] text-slate-900">
          {token.slice(1, -1)}
        </code>
      );
    } else if (token.startsWith("*") && token.endsWith("*")) {
      nodes.push(
        <em key={`em-${key}`} className="italic">
          {token.slice(1, -1)}
        </em>
      );
    }

    lastIndex = index + token.length;
    key += 1;
  }

  if (lastIndex < content.length) {
    nodes.push(content.slice(lastIndex));
  }

  return nodes.length ? nodes : content;
}
