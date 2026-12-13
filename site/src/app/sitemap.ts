import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/seo";

export default function sitemap(): MetadataRoute.Sitemap {
  // Sections are fragment links; legacy app routes redirect to another host.
  // Omit lastModified until a reliable content revision timestamp is available.
  return [{ url: `${SITE_URL}/` }];
}
