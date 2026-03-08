import { SkuDetailView } from "@/components/sku-detail-view";

export default function SkuDetailPage({ params }: { params: { id: string } }) {
  return <SkuDetailView skuId={params.id.toUpperCase()} />;
}
