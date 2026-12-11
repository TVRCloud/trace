// The edge of every form field (Input, Textarea, NativeSelect, InputGroup, the pickers' triggers): a 1px
// `fieldBorder` outline that holds 3:1 on bg, card and card2 (WCAG 1.4.11), the ember border plus a 1px ring when
// focused (2px in all), and the error colour when invalid, still thicker while focused so focus never disappears.
// The colours are tokens (packages/ui-tokens: fieldBorder, fieldFocus, fieldError).

/** For a field that is itself the focusable element. */
export const FIELD_FRAME =
  "border border-field transition-[border-color,box-shadow] duration-150 outline-none focus-visible:border-field-focus focus-visible:ring-1 focus-visible:ring-field-focus aria-invalid:border-field-error aria-invalid:focus-visible:border-field-error aria-invalid:focus-visible:ring-field-error";

/** For a wrapper whose control sits inside it (InputGroup): the same look, driven by the control. */
export const FIELD_FRAME_WITHIN =
  "border border-field transition-[border-color,box-shadow] duration-150 has-[[data-slot=input-group-control]:focus-visible]:border-field-focus has-[[data-slot=input-group-control]:focus-visible]:ring-1 has-[[data-slot=input-group-control]:focus-visible]:ring-field-focus has-[[data-slot][aria-invalid=true]]:border-field-error has-[[data-slot][aria-invalid=true]:focus-visible]:ring-field-error";
