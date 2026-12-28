;;; wnn-close-tests.el --- Final reply and disconnect tests -*- lexical-binding: t; -*-

;; Run with emacs -Q --batch -L BUILD -l tests/wnn-close-tests.el
;;          -f ert-run-tests-batch-and-exit after configuring Tamago.
(require 'ert)
(require 'cl-lib)
(require 'egg)
(load "egg/wnn")

(defun tamago-test-close (chunks)
  "Deliver CHUNKS during JS_CLOSE.  The last chunk also closes the pipe."
  (let* ((buf (generate-new-buffer " *wnn-test*"))
         (p (make-pipe-process :name "wnn-test" :buffer buf :sentinel #'ignore :noquery t))
         (other (vector nil))
         (wnn-environments (list (vector p) other))
         (comm-accept-timeout 1))
    (unwind-protect
        (cl-letf (((symbol-function 'process-send-region)
                   (lambda (proc start end)
                     (should (eq proc p))
                     (should (equal (buffer-substring start end) "\0\0\0\3"))))
                  ((symbol-function 'accept-process-output)
                   (lambda (proc &rest _)
                     (should (eq proc p))
                     (when chunks
                       (let ((bytes (pop chunks)))
                         (save-excursion (goto-char (point-max)) (insert bytes))
                         (unless chunks
                           (delete-process p)
                           (wnn-comm-sentinel p "closed")
                           (should (buffer-live-p buf))
                           (should (equal wnn-environments (list other))))
                         (> (length bytes) 0))))))
          (wnnrpc-close p))
      (if (process-live-p p)
          (progn (delete-process p) (when (buffer-live-p buf) (kill-buffer buf)))
        (when (buffer-live-p buf)
          (kill-buffer buf)
          (ert-fail "Leaked Wnn input buffer"))))))

(ert-deftest tamago-wnn-close-final-reply ()
  (should (= 0 (tamago-test-close '("\0\0\0\0"))))
  (should (= 7 (tamago-test-close '("\0\0" "\0\7")))))

(ert-deftest tamago-wnn-close-incomplete-reply ()
  (dolist (chunks '(("") ("\0\0")))
    (let ((err (should-error (tamago-test-close chunks) :type 'egg-error)))
      (should (string-match-p "closed" (cadr err))))))

(ert-deftest tamago-wnn-close-live-timeout ()
  (let ((err (should-error (tamago-test-close nil) :type 'egg-error)))
    (should (string-match-p "timeout" (cadr err)))))

(ert-deftest tamago-wnn-close-outside-rpc ()
  (let* ((buf (generate-new-buffer " *wnn-test*"))
         (p (make-pipe-process :name "wnn-test" :buffer buf :sentinel #'ignore :noquery t))
         (wnn-environments (list (vector p))))
    (delete-process p)
    (wnn-comm-sentinel p "closed")
    (should-not (buffer-live-p buf))
    (should-not wnn-environments)))
