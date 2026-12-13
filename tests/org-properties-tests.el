;;; org-properties-tests.el --- Tamago property isolation tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'org)

(defconst tamago-test-source
  (file-name-as-directory
   (expand-file-name
    (or (getenv "TAMAGO_TEST_SOURCE") "..")
    (file-name-directory (or load-file-name buffer-file-name)))))
(add-to-list 'load-path tamago-test-source)
(require 'egg)
(require 'its)
(require 'egg-cnv)
(require 'its/hira)

(ert-deftest tamago-org-its-state-survives-verbatim-fontification ()
  "Org's real fontifier must not erase ITS fence state."
  (with-temp-buffer
    (org-mode)
    (insert "~")
    (its-setup-fence-mode)
    (let ((cursor (point))
          (inhibit-read-only t))
      (goto-char (point-max))
      (insert "~")
      (goto-char cursor)
      (should (its-in-fence-p))
      (font-lock-ensure (point-min) (point-max))
      ;; This confirms that the tested Org path really removed the property.
      (should-not (get-text-property cursor 'intangible))
      (should (its-in-fence-p)))))

(ert-deftest tamago-org-bunsetsu-survives-verbatim-fontification ()
  "Keep each clause and its boundaries after Org cleans intangible."
  (with-temp-buffer
    (org-mode)
    (insert "~")
    (let* ((backend 'egg-conversion-backend-noconv)
           (first (egg-bunsetsu-create backend (vector "日本" 'Japanese)))
           (second (egg-bunsetsu-create backend (vector "語" 'Japanese)))
           (inhibit-read-only t))
      (egg-insert-bunsetsu-list backend (list first second) t)
      (insert "~")
      (font-lock-ensure (point-min) (point-max))
      (should-not (get-text-property 2 'intangible))
      (should (eq (egg-get-bunsetsu-info 2) first))
      (should (= (egg-next-bunsetsu-point 2) 5))
      (should (eq (egg-get-bunsetsu-info 5) second))
      (should (= (egg-previous-bunsetsu-point 6) 5)))))

(ert-deftest tamago-its-state-ignores-foreign-intangible-values ()
  "Other packages may remove or overwrite the special property."
  (with-temp-buffer
    (its-setup-fence-mode)
    (let ((cursor (point))
          (inhibit-read-only t))
      (dolist (value '(nil t foreign-package))
        (put-text-property cursor (1+ cursor) 'intangible value)
        (should (its-in-fence-p))))))

(ert-deftest tamago-its-input-motion-and-confirmation ()
  "Real kana entry, movement and confirmation work in both major modes."
  (dolist (mode '(text-mode org-mode))
    (with-temp-buffer
      (funcall mode)
      (its-select-hiragana)
      (its-start ?k nil)
      (let ((last-command-event ?a)) (its-self-insert-char))
      (let ((last-command-event ?n)) (its-self-insert-char))
      (let ((last-command-event ?a)) (its-self-insert-char))
      (should (equal (buffer-substring-no-properties
                      (point-min) (point-max)) "|かな!|"))
      (its-backward-SYL 1)
      (should (its-in-fence-p))
      (let ((cursor (point)))
        (its-forward-SYL 1)
        (should (= (point) (1+ cursor))))
      (its-exit-mode)
      (should (equal (buffer-string) "かな"))
      (should-not (text-properties-at (point-min))))))

(ert-deftest tamago-its-continues-after-org-fontification ()
  "Continue actual kana input after fontifying an Org code span."
  (with-temp-buffer
    (org-mode)
    (insert "~")
    (its-select-hiragana)
    (its-start ?k nil)
    (let ((last-command-event ?a)) (its-self-insert-char))
    (let ((cursor (point))
          (inhibit-read-only t))
      (goto-char (point-max))
      (insert "~")
      (goto-char cursor)
      (font-lock-ensure (point-min) (point-max))
      (should (its-in-fence-p))
      (let ((last-command-event ?n)) (its-self-insert-char))
      (let ((last-command-event ?a)) (its-self-insert-char))
      (its-exit-mode)
      (should (equal (buffer-substring-no-properties
                      (point-min) (point-max)) "~かな~")))))

(ert-deftest tamago-legacy-cursor-barriers-are-retained ()
  "Preserve the existing intangible cursor barrier outside Org."
  (with-temp-buffer
    (its-setup-fence-mode)
    (should (eq (get-text-property (point-min) 'intangible) 'its-part-1))
    (should (eq (get-text-property (point) 'intangible) 'its-part-2)))
  (let* ((backend 'egg-conversion-backend-noconv)
         (clause (egg-bunsetsu-create backend (vector "日本語" 'Japanese)))
         (text (egg-make-bunsetsu backend clause t)))
    (should (eq (get-text-property 0 'intangible text) clause))))
