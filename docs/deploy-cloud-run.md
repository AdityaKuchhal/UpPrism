# Deploying the API to Cloud Run

The API runs on Google Cloud Run from `backend/Dockerfile`. Cloud Build builds the image from source, so Docker isn't needed locally.

## One-time setup

```bash
brew install --cask google-cloud-sdk
gcloud auth login
gcloud projects create upprism-api --set-as-default   # or: gcloud config set project <existing-id>
gcloud services enable run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com secretmanager.googleapis.com
```

Billing has to be linked to the project (Console > Billing). At our traffic it stays inside the free tier.

Secrets go in Secret Manager, not in plain env vars. Copy each value from `backend/.env`, then run the matching line (it reads the clipboard and strips the trailing newline, which would otherwise end up in the secret):

```bash
pbpaste | tr -d '\n' | gcloud secrets create supabase-service-key --data-file=-
pbpaste | tr -d '\n' | gcloud secrets create anthropic-api-key --data-file=-
```

Let the Cloud Run service account read them:

```bash
SA="$(gcloud projects describe $(gcloud config get project) --format='value(projectNumber)')-compute@developer.gserviceaccount.com"
for s in supabase-service-key anthropic-api-key; do
  gcloud secrets add-iam-policy-binding $s --member="serviceAccount:$SA" --role=roles/secretmanager.secretAccessor
done
```

Newer projects don't give the default compute account build rights, so the first `--source` deploy fails with a 403 on `storage.objects.get`. Grant it the Cloud Build role once:

```bash
gcloud projects add-iam-policy-binding $(gcloud config get project) --member="serviceAccount:$SA" --role=roles/cloudbuild.builds.builder --condition=None
```

## Deploy

From the repo root:

```bash
gcloud run deploy upprism-api \
  --source backend \
  --region northamerica-northeast2 \
  --allow-unauthenticated \
  --min-instances 0 --max-instances 3 \
  --set-env-vars NODE_ENV=production,SUPABASE_URL=<supabase-url>,ANTHROPIC_MODEL=claude-haiku-5-5 \
  --update-secrets SUPABASE_SERVICE_KEY=supabase-service-key:latest,ANTHROPIC_API_KEY=anthropic-api-key:latest
```

`--allow-unauthenticated` is right here: the API checks the Supabase JWT on every `/v1` route itself.

Re-run the same command to ship a new version.

## Check it

```bash
curl https://<service-url>/health          # {"status":"ok"}
```

Then set the app's `API_BASE_URL` to `https://<service-url>`. No path: the app adds `/v1` itself, so `.../v1` or `.../api/v1` gives 404s on every call.

## Current service

- Project `project-8d874b11-692f-43e6-840`, region `northamerica-northeast2` (Toronto)
- URL `https://upprism-api-913713027107.northamerica-northeast2.run.app`
