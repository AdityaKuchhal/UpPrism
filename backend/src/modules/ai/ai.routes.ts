import { Router } from 'express';
import { z } from 'zod';

import { sendSuccess } from '../../lib/response.js';
import { validate } from '../../middleware/validate.js';
import { getSummary } from './summary.service.js';
import { supabaseSummaryStore } from './summary.store.js';

/**
 * AI wording (FT-037). The app calls this API; it never calls the provider
 * and never holds a provider key.
 */
export const aiRouter = Router();

const summaryBody = z.object({ child_id: z.uuid() });

aiRouter.post('/summary', validate('body', summaryBody), async (req, res, next) => {
  try {
    const { child_id } = req.body as z.infer<typeof summaryBody>;
    const summary = await getSummary(req.user!.id, child_id, supabaseSummaryStore);
    sendSuccess(res, summary, req.requestId);
  } catch (err) {
    next(err);
  }
});
