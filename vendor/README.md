# Frontend dependencies

Bootstrap 5.3.8 (MIT) and Popper 2.11.8 (MIT) are vendored locally.
No Node, npm, Sass compiler or Bootstrap gem is required.

Sources:
- https://cdn.jsdelivr.net/npm/bootstrap@5.3.8/dist/css/bootstrap.min.css
- https://cdn.jsdelivr.net/npm/bootstrap@5.3.8/dist/js/bootstrap.esm.min.js
- https://cdn.jsdelivr.net/npm/@popperjs/core@2.11.8/+esm

Bootstrap CSS lives in app/assets/stylesheets/bootstrap.min.css.
ES modules live in vendor/javascript and are pinned in config/importmap.rb.
Preserve upstream license headers when updating these files.
