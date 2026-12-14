import { HeaderAction } from "@/components/layout/header-action";
import { useNavigate } from "@tanstack/react-router";
import { Megaphone } from "lucide-react";
import { useState } from "react";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import type { MessagesTab } from "../utils/messages-search";
import { AdminActions } from "./admin-actions";
import { DeliveryQueue } from "./delivery-queue";
import { NewMessagePanel } from "./new-message-panel";
import { SentSplit } from "./sent-split";

/**
 * Messages: Sent (a list and the chosen message beside it) and Delivery queue (what is waiting to go out), as tabs kept
 * in the address. "New message", top right, opens the panel; coming from Users > Send message opens it with that person
 * chosen. After a send the panel closes and the new message is selected in Sent.
 */
export function MessagesConsole({ preselect, tab, id }: { preselect?: string | undefined; tab: MessagesTab; id?: string | undefined }) {
  const navigate = useNavigate({ from: "/admin/messages" });
  const [composing, setComposing] = useState(!!preselect);
  return (
    <div className="grid gap-4.5">
      <AdminActions>
        <HeaderAction icon={<Megaphone aria-hidden="true" />} label="New message" onClick={() => setComposing(true)} />
      </AdminActions>
      <Tabs value={tab} onValueChange={(next) => void navigate({ search: next === "queue" ? { tab: "queue" } : {} })}>
        <TabsList variant="line" className="justify-start">
          <TabsTrigger value="sent" className="flex-none">
            Sent
          </TabsTrigger>
          <TabsTrigger value="queue" className="flex-none">
            Delivery queue
          </TabsTrigger>
        </TabsList>
        <TabsContent value="sent" className="pt-3">
          <SentSplit selectedId={id} onNew={() => setComposing(true)} />
        </TabsContent>
        <TabsContent value="queue" className="pt-3">
          <DeliveryQueue />
        </TabsContent>
      </Tabs>
      <NewMessagePanel
        open={composing}
        onOpenChange={(open) => {
          setComposing(open);
          // Closed without sending: drop the person from the address so a reload doesn't reopen the panel.
          if (!open && preselect) void navigate({ search: (prev) => ({ ...(prev.tab ? { tab: prev.tab } : {}), ...(prev.id ? { id: prev.id } : {}) }) });
        }}
        preselect={preselect}
        onSent={(sentId) => {
          setComposing(false);
          void navigate({ search: { id: sentId } });
        }}
      />
    </div>
  );
}
