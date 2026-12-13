import { useEffect } from "react";
import { type RadioState, nextRadio, tabStop } from "@/utils/radio-nav";

// Every `role="radiogroup"` in the app gets its keyboard behaviour here, once,
// instead of in each picker: one tab stop on the selected choice and arrow keys,
// Home and End to move (utils/radio-nav.ts). Arrow keys also select, as radios
// do, except in a group marked `data-radio-focus` (a choice that saves at once:
// the arrows only move focus, and Space or Enter chooses).

const GROUP = '[role="radiogroup"]';
const RADIO = '[role="radio"]';

const radiosOf = (group: Element) => [...group.querySelectorAll<HTMLElement>(RADIO)];
const stateOf = (radio: HTMLElement): RadioState => ({ checked: radio.getAttribute("aria-checked") === "true", disabled: radio.hasAttribute("disabled") || radio.getAttribute("aria-disabled") === "true" });

function syncTabStops(group: Element) {
  const radios = radiosOf(group);
  const stop = tabStop(radios.map(stateOf));
  radios.forEach((radio, i) => {
    const want = i === stop ? "0" : "-1";
    if (radio.getAttribute("tabindex") !== want) radio.setAttribute("tabindex", want);
  });
}

/** The radio groups a DOM change touched. */
function groupsIn(node: Node, into: Set<Element>) {
  if (!(node instanceof Element)) return;
  const own = node.closest(GROUP);
  if (own) into.add(own);
  for (const group of node.querySelectorAll(GROUP)) into.add(group);
}

/** Mount once (the app shell): gives every radio group roving tab stops and arrow-key movement. */
export function useRadioKeys() {
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey || !(e.target instanceof HTMLElement)) return;
      const group = e.target.closest(GROUP);
      if (!group || !e.target.matches(RADIO)) return;
      const radios = radiosOf(group);
      const to = nextRadio(radios.map(stateOf), radios.indexOf(e.target), e.key);
      const target = to === null ? undefined : radios[to];
      if (!target) return;
      e.preventDefault();
      target.focus();
      if (!group.hasAttribute("data-radio-focus")) target.click();
    };
    document.addEventListener("keydown", onKeyDown);

    for (const group of document.querySelectorAll(GROUP)) syncTabStops(group);
    let frame = 0;
    const touched = new Set<Element>();
    const observer = new MutationObserver((records) => {
      for (const record of records) {
        groupsIn(record.target, touched);
        for (const added of record.addedNodes) groupsIn(added, touched);
      }
      if (frame || touched.size === 0) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        for (const group of touched) if (group.isConnected) syncTabStops(group);
        touched.clear();
      });
    });
    observer.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ["aria-checked", "disabled"] });
    return () => {
      document.removeEventListener("keydown", onKeyDown);
      observer.disconnect();
      cancelAnimationFrame(frame);
    };
  }, []);
}
