import { MAX_PEOPLE, type Person, addPerson, removePerson } from "./announcement";

/** What the people picker can do to the chosen list. Every action returns the same array when nothing changes. */
export type PickerAction =
  | { type: "add"; person: Person }
  | { type: "remove"; id: string }
  /** Choosing someone already chosen takes them off, so a result row works as a checkbox. */
  | { type: "toggle"; person: Person }
  /** Backspace in an empty search box. */
  | { type: "removeLast" }
  | { type: "clear" };

export function pickerReducer(people: readonly Person[], action: PickerAction): readonly Person[] {
  switch (action.type) {
    case "add":
      return addPerson(people, action.person);
    case "remove":
      return removePerson(people, action.id);
    case "toggle":
      return people.some((p) => p.id === action.person.id) ? removePerson(people, action.person.id) : addPerson(people, action.person);
    case "removeLast":
      return people.length === 0 ? people : people.slice(0, -1);
    case "clear":
      return people.length === 0 ? people : [];
  }
}

/** Whether another person can be added. */
export function pickerFull(people: readonly Person[]): boolean {
  return people.length >= MAX_PEOPLE;
}

/**
 * Whether Enter may choose the highlighted row. Not while the list is closed, the term is too short, or a search is
 * still on its way (the rows shown then belong to an earlier term).
 */
export function enterMayPick(state: { open: boolean; ready: boolean; searching: boolean }): boolean {
  return state.open && state.ready && !state.searching;
}
