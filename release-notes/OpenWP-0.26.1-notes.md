Fixed:

* **Keys typed in the Find and replace window could change the document.**
  With that window or the Spelling window in front, Ctrl+X, Ctrl+C, Ctrl+V,
  Ctrl+A, Ctrl+Z and Ctrl+Y went to the document behind it: Ctrl+A then
  Ctrl+V in the Find field replaced the whole document with what was pasted.
  They now work in the field being typed in.  Updating is recommended.
* **The Close button and the Esc key** now close the Find and replace window
  (only the X in its corner did).
