# Supabase Edge Functions

## `delete-account`

This function verifies the caller's access token, then uses the server-only
`SUPABASE_SERVICE_ROLE_KEY` to delete that same Auth user. Do not put that key
in the iOS app or in Git.

Deploy after installing and logging in to the Supabase CLI:

```sh
supabase functions deploy delete-account
```

After deployment, sign in with a disposable test account and use **マイページ →
アカウントを削除**. Confirm that the account can no longer sign in and that its
`pf_profiles`, wallet, ledger, inventory, event membership and mission rows are
gone through their foreign-key cascades.
