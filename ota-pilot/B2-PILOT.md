# Private B2 pilot
This is separate from the current KV pilot; default and existing activation files continue to use KV. Deployment is not a customer feature. The B2 pilot permits one IPA up to 64 MiB per upload authorization and requires the normal signed-bundle/provisioning checks in the iOS client.

The Worker authorizes the pilot and issues an S3 presigned PUT scoped to one random object, a fixed content length, and a 10-minute window. The app sends the IPA straight to B2 without sending a Worker credential along with it. After upload the Worker checks the exact object size and version; the iOS manifest links directly to that B2 version. No IPA or signing key is stored in the Worker or the job KV.

Deploy three modules: `b2-direct-entry.mjs`, `b2-direct.mjs`, and the MIT-licensed `src/main.js` from [aws4fetch at the pinned revision](https://github.com/mhart/aws4fetch/blob/f279a7ea80611b6f601617d7b3234054990165ae/src/main.js), uploaded as `aws4fetch.mjs`. The existing KV pilot modules do not change.

- Plain variables: `PUBLIC_ORIGIN` (dedicated HTTPS Worker), `B2_BUCKET`, `B2_ENDPOINT`, `B2_REGION`, `B2_PREFIX`, `UPLOAD_ENABLED_UNTIL` (Unix seconds).
- Secrets: `B2_KEY_ID`, `B2_APPLICATION_KEY` scoped to the private bucket/prefix, and a separate 64-hex `PILOT_UPLOAD_SECRET`.
- Binding: a dedicated free `B2_JOBS` KV namespace, used for small ticket metadata only.
- Before uploading customer files, configure a B2 lifecycle rule for only the `pilot/` prefix to hide and then delete expired file versions, including older versions. One-hour expiry revokes install links, not B2 bytes. For a private smoke test, explicitly delete the exact test object version after the check.
- Keep the Worker private by default and the upload authorization short; don't distribute pilot credentials in public artifacts. Verify account storage and egress caps before opening to more than the owner.
- A new Ksign iPhoneOS build and a private activation for the dedicated B2 origin are required. Do not point an existing KV-only IPA at B2.
