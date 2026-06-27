# cannes — setup

A single-user note app (Today / Backlog / Archive). Each page is one plain-text
file stored in your own S3 bucket:

```
today.txt
backlog.txt
archive.txt
```

Every running instance polls S3 on a tight interval (default **2s**) and reloads
a file when its ETag changes, so edits on one device show up on the others a
couple seconds later. Saves are **last-write-wins** (fine for a single user).

---

## Quick path: provisioning script

The bucket, scoped IAM user/policy, and the seed note files are the app's
datastore deployment. They're codified in **`scripts/provision_aws.sh`**, which
is idempotent (safe to re-run) and never overwrites existing notes.

```bash
# Authenticate the CLI with admin credentials first (see step 0 below), then:
./scripts/provision_aws.sh                 # create/reconcile everything
./scripts/provision_aws.sh --rotate-key    # also mint a fresh app access key
```

Override defaults via env vars: `CANNES_BUCKET`, `CANNES_REGION`,
`CANNES_PREFIX`, `CANNES_IAM_USER`, `CANNES_POLICY`.

The script handles steps 1–2 below and the file seeding automatically. The
manual walkthrough that follows documents what it does (and the one-time admin
setup it assumes).

---

## 1. Create the S3 bucket

Pick a bucket name **without dots** (so HTTPS virtual-hosting works), e.g.
`cannes-notes-<yourname>`. Keep the bucket **private** (block all public access).

With the AWS CLI:

```bash
REGION=us-east-1
BUCKET=cannes-notes-mike   # must be globally unique, no dots

# us-east-1 must NOT pass a LocationConstraint; every other region must.
if [ "$REGION" = "us-east-1" ]; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION"
fi

# Keep it private.
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

You don't need to pre-create the three `.txt` files — the app creates each one
on first save. (Optional: `printf '' | aws s3 cp - s3://$BUCKET/today.txt` etc.)

## 2. Create a least-privilege IAM user

The app only needs to read and write those objects in that one bucket.

Save this as `cannes-policy.json` (replace the bucket name):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "CannesObjects",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "arn:aws:s3:::cannes-notes-mike/*"
    },
    {
      "Sid": "CannesList",
      "Effect": "Allow",
      "Action": ["s3:ListBucket"],
      "Resource": "arn:aws:s3:::cannes-notes-mike"
    }
  ]
}
```

> `s3:ListBucket` (scoped to the bucket itself, note the ARN has no `/*`) is
> required so that a `HEAD`/`GET` on a **not-yet-created** file returns `404`
> instead of `403 Forbidden`. Without it, the app errors on any page whose
> `.txt` file doesn't exist yet. The app never reads ACLs, so `s3:GetObjectAcl`
> is not needed.

```bash
aws iam create-user --user-name cannes-app
aws iam put-user-policy --user-name cannes-app \
  --policy-name cannes-s3 --policy-document file://cannes-policy.json

# Create the static access key the app will use:
aws iam create-access-key --user-name cannes-app
```

That last command prints an `AccessKeyId` and `SecretAccessKey`. Copy them — the
secret is only shown once.

## 3. Configure the app

Launch cannes and click **Configure S3** (or the gear icon), then enter:

| Field             | Value                                  |
|-------------------|----------------------------------------|
| S3 bucket name    | `cannes-notes-mike`                    |
| AWS region        | `us-east-1`                            |
| Access key ID     | from `create-access-key`               |
| Secret access key | from `create-access-key`               |
| Key prefix        | optional, e.g. `cannes/` (blank = root)|
| Poll interval     | `2` seconds                            |

Settings are stored locally on the device (via `SharedPreferences`) and are
**never** committed to source control. Because the IAM user is scoped to just
these objects, a leaked key can only read/write your notes in this one bucket —
revoke it any time with `aws iam delete-access-key`.

---

## Running

```bash
flutter run -d macos      # macOS
flutter run -d windows    # Windows (run on a Windows machine)
flutter run -d <ios-id>   # iOS (needs a configured signing team in Xcode)
```

Build release artifacts:

```bash
flutter build macos
flutter build windows
flutter build ios
```

### Platform notes
- **macOS** is sandboxed; the `com.apple.security.network.client` entitlement is
  already enabled in `macos/Runner/*.entitlements` so S3 calls work.
- **iOS** talks to S3 over HTTPS, so no App Transport Security exceptions are
  needed. You'll need to set a signing team in Xcode before deploying to a
  device.
- **Windows** needs no extra configuration.
