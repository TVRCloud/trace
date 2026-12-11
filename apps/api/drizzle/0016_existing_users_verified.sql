-- Email verification (ADR 0034): accounts made before it are trusted, so nobody who signed up earlier is asked to
-- verify. New accounts start unverified and get a verification email; verification is soft (no lockout).
-- updated_at is left alone so no open form reads this as a change made on another device.
UPDATE `user` SET `email_verified` = 1 WHERE `email_verified` = 0;
