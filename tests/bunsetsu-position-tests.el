;;; bunsetsu-position-tests.el --- Clause position regressions -*- lexical-binding: t; -*-
(require 'ert)
(require 'cl-lib)
(require 'org)
(add-to-list 'load-path
             (expand-file-name (or (getenv "TAMAGO_TEST_SOURCE") "..")
                               (file-name-directory load-file-name)))
(require 'egg)
(require 'egg-cnv)

(defun tamago-position-clause (text)
  (egg-bunsetsu-create 'egg-conversion-backend-noconv (vector text 'Japanese)))

(defun tamago-position-fixture (mode)
  (funcall mode)
  (let* ((inhibit-read-only t)
         (backend '(0 (egg-conversion-backend-noconv egg-conversion-backend-noconv)))
         (clauses (mapcar #'tamago-position-clause '("私の" "なまえは" "です"))))
    (insert "~")
    (egg-insert-bunsetsu-list backend clauses t)
    (insert "~")
    ;; Fontification/state preservation is covered by the separate Org fix.
    clauses))

(ert-deftest tamago-candidate-target-independent-of-position ()
  (dolist (mode '(text-mode org-mode))
    (dolist (offset '(0 1 2 3 4)) ; includes the separator after なまえは
      (with-temp-buffer
        (let ((clauses (tamago-position-fixture mode)))
          (goto-char (+ 5 offset))
          (pcase-let ((`(,b ,prev ,next ,_) (egg-get-candsel-target-minor)))
            (should (equal b (list (nth 1 clauses))))
            (should (equal prev (list (nth 0 clauses))))
            (should (equal next (list (nth 2 clauses)))))
          (pcase-let ((`(,b ,prev ,next ,_) (egg-get-candsel-target-major)))
            (should (equal b (list (nth 1 clauses))))
            (should (equal prev (list (nth 0 clauses))))
            (should (equal next (list (nth 2 clauses))))))))))

(ert-deftest tamago-replacement-deletes-whole-clause-once ()
  (dolist (mode '(text-mode org-mode))
    (dolist (offset '(0 1 2 3 4))
      (with-temp-buffer
        (let* ((clauses (tamago-position-fixture mode))
               (replacement (tamago-position-clause "名前は"))
               (inhibit-read-only t))
          (goto-char (+ 5 offset))
          (egg-insert-new-bunsetsu (list (nth 1 clauses)) nil
                                 (list (list replacement) nil nil))
          (should (equal (buffer-substring-no-properties (point-min) (point-max))
                         "~私の 名前は です~"))
          (should (eq (egg-get-bunsetsu-info 5) replacement))
          (should (eq (egg-get-bunsetsu-info 9) (nth 2 clauses)))
          (should (= (point) 5)))))))

(ert-deftest tamago-reconversion-replaces-entire-clause ()
  (dolist (mode '(text-mode org-mode))
    (dolist (offset '(0 1 2 3 4))
      (with-temp-buffer
        (tamago-position-fixture mode)
        (goto-char (+ 5 offset))
        (egg-reconvert-bunsetsu nil)
        (should (equal (buffer-substring-no-properties (point-min) (point-max))
                       "~私の なまえは です~"))))))

(ert-deftest tamago-previous-major-clause-has-no-duplicates ()
  (dolist (offset '(0 1 2 3 4))
    (with-temp-buffer
      (let* ((clauses (tamago-position-fixture 'text-mode))
             (inhibit-read-only t))
        ;; Make the first two minor clauses one major clause.
        (put-text-property 2 5 'egg-major-continue t)
        (goto-char (+ 10 (min offset 1)))
        (should (equal (egg-get-previous-major-bunsetsu (point))
                       (list (nth 0 clauses) (nth 1 clauses))))))))

(ert-deftest tamago-candidate-command-replaces-only-target ()
  (dolist (major '(nil t))
    (dolist (offset '(0 1 2 3 4))
      (with-temp-buffer
        (let* ((clauses (tamago-position-fixture 'text-mode))
               (replacement (tamago-position-clause "名前は")))
          (goto-char (+ 5 offset))
          ;; Stub the server reply, keeping the actual candidate command,
          ;; target collection, replacement, and point movement intact.
          (cl-letf (((symbol-function 'egg-list-candidates)
                     (lambda (&rest _) '(0 "なまえは" "名前は")))
                    ((symbol-function 'egg-decide-candidate)
                     (lambda (b _ prev next)
                       (should (equal b (list (nth 1 clauses))))
                       (should (equal prev (list (nth 0 clauses))))
                       (should (equal next (list (nth 2 clauses))))
                       (list (list replacement) nil nil))))
            (funcall (if major #'egg-next-candidate-major #'egg-next-candidate-minor) 1))
          (should (equal (buffer-substring-no-properties (point-min) (point-max))
                         "~私の 名前は です~")))))))

(ert-deftest tamago-replacement-preserves-boundary-markers ()
  (dolist (marker-position '(5 10))
    (dolist (offset '(0 2 4))
      (with-temp-buffer
        (let* ((clauses (tamago-position-fixture 'text-mode))
               (replacement (tamago-position-clause "名前は"))
               (marker (copy-marker marker-position))
               (mark-ring (list marker))
               (inhibit-read-only t))
          (unwind-protect
              (progn
                (goto-char (+ 5 offset))
                (egg-insert-new-bunsetsu (list (nth 1 clauses)) nil
                                       (list (list replacement) nil nil))
                (should (equal (buffer-substring-no-properties (point-min) (point-max))
                               "~私の 名前は です~"))
                (should (= (marker-position marker) (if (= marker-position 5) 5 9))))
            (set-marker marker nil)))))))

(ert-deftest tamago-replacement-can-rewrite-neighbor-clauses ()
  (dolist (rewrite-previous '(nil t))
    (dolist (rewrite-next '(nil t))
      (dolist (marker-position '(nil 5 10 12))
        (dolist (offset '(0 1 4))
          (with-temp-buffer
            (let* ((clauses (tamago-position-fixture 'text-mode))
                   (replacement (tamago-position-clause "名前は"))
                   (previous (and rewrite-previous (list (tamago-position-clause "僕の"))))
                   (next (and rewrite-next (list (tamago-position-clause "だ"))))
                   (marker (and marker-position (copy-marker marker-position)))
                   (mark-ring (and marker (list marker)))
                   (inhibit-read-only t))
              (unwind-protect
                  (progn
                    (goto-char (+ 5 offset))
                    (egg-insert-new-bunsetsu (list (nth 1 clauses))
                                           (and rewrite-next (list (nth 2 clauses)))
                                           (list (list replacement) previous next))
                    (should (equal (buffer-substring-no-properties (point-min) (point-max))
                                   (concat "~" (if rewrite-previous "僕の" "私の")
                                           " 名前は " (if rewrite-next "だ" "です") "~"))))
                (when marker (set-marker marker nil))))))))))

(ert-deftest tamago-replacement-at-first-and-last-clauses ()
  (dolist (mode '(text-mode org-mode))
    (dolist (target '(0 2))
      (dolist (offset '(0 1))
        (with-temp-buffer
          (let* ((clauses (tamago-position-fixture mode))
                 (replacement (tamago-position-clause (if (= target 0) "僕の" "でした")))
                 (inhibit-read-only t))
            (goto-char (+ (if (= target 0) 2 10) offset))
            (egg-insert-new-bunsetsu (list (nth target clauses)) nil
                                   (list (list replacement) nil nil))
            (should (equal (buffer-substring-no-properties (point-min) (point-max))
                           (if (= target 0) "~僕の なまえは です~" "~私の なまえは でした~")))
            (should (eq (egg-get-bunsetsu-last (- (point-max) 2)) t))))))))
