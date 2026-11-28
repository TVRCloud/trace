import { createFileRoute } from "@tanstack/react-router";
import { CategoriesPage } from "@/features/categories/components/categories-page";
import { categoriesQuery } from "@/lib/categories";

export const Route = createFileRoute("/_app/categories")({
  head: () => ({ meta: [{ title: "Categories · Trace" }] }),
  loader: ({ context }) => void context.queryClient.prefetchQuery(categoriesQuery),
  component: CategoriesPage,
});
