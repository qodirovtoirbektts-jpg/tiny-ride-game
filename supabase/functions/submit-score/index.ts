import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const body = await req.json()
    const { device_id, username, track_id, distance, score, vehicle_used } = body

    const cleanDeviceId = typeof device_id === 'string' ? device_id.trim() : ''

    // 1. Majburiy maydonlar va device_id formati tekshiruvi
    if (
      !/^[A-Za-z0-9_-]{8,128}$/.test(cleanDeviceId) ||
      typeof distance !== 'number' ||
      !Number.isFinite(distance) ||
      typeof score !== 'number' ||
      !Number.isFinite(score)
    ) {
      return new Response(JSON.stringify({ error: 'Noto‘g‘ri ma’lumot yoki device_id formati' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    const roundedDistance = Math.round(distance)
    const roundedScore = Math.round(score)
    const safeUsername = String(username ?? 'Racer').trim().slice(0, 18) || 'Racer'
    const safeTrackId = String(track_id ?? 'valley_01').trim() || 'valley_01'
    const safeVehicle = String(vehicle_used ?? 'buggy').trim() || 'buggy'

    // 2. Anti-Cheat mantiqiy tekshiruvi (schema.sql va BackendService bilan sinxron)
    const maxPlausibleScore = Math.max(roundedDistance, 10) * 120 + 2500
    if (
      roundedDistance < 0 ||
      roundedDistance > 100000 ||
      roundedScore < 0 ||
      roundedScore > maxPlausibleScore
    ) {
      return new Response(JSON.stringify({ error: 'Anti-cheat: Shubhali natija rad etildi' }), {
        status: 403,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    // 3. Rate limiting (oxirgi yozuvdan kamida 5 soniya o'tgan bo'lishi shart)
    const { data: recentRow } = await supabase
      .from('leaderboard')
      .select('updated_at')
      .eq('device_id', cleanDeviceId)
      .order('updated_at', { ascending: false })
      .limit(1)
      .maybeSingle()

    if (recentRow?.updated_at) {
      const elapsedMs = Date.now() - Date.parse(recentRow.updated_at)
      if (Number.isFinite(elapsedMs) && elapsedMs < 5000) {
        return new Response(JSON.stringify({ error: 'Juda tez so‘rov yuborildi (kamida 5 soniya kuting)' }), {
          status: 429,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        })
      }
    }

    // 4. Profil mavjudligini ta'minlash (mavjud balans/upgradelarni o'zgartirmasdan)
    const { error: profileError } = await supabase.from('player_profiles').upsert(
      { device_id: cleanDeviceId, username: safeUsername },
      { onConflict: 'device_id', ignoreDuplicates: true }
    )
    if (profileError) throw profileError

    // 5. Joriy rekordni tekshirish va faqat leaderboard ni yangilash
    const { data: currentRecord } = await supabase
      .from('leaderboard')
      .select('best_score, best_distance, vehicle_used')
      .eq('device_id', cleanDeviceId)
      .eq('track_id', safeTrackId)
      .maybeSingle()

    const isNewBest =
      !currentRecord ||
      roundedScore > currentRecord.best_score ||
      roundedDistance > currentRecord.best_distance

    if (isNewBest) {
      const nextBestDist = Math.max(roundedDistance, currentRecord?.best_distance ?? 0)
      const nextBestScore = Math.max(roundedScore, currentRecord?.best_score ?? 0)
      const nextVehicle =
        !currentRecord || roundedDistance >= currentRecord.best_distance
          ? safeVehicle
          : currentRecord.vehicle_used

      const { error: upsertError } = await supabase
        .from('leaderboard')
        .upsert(
          {
            device_id: cleanDeviceId,
            username: safeUsername,
            track_id: safeTrackId,
            best_distance: nextBestDist,
            best_score: nextBestScore,
            vehicle_used: nextVehicle,
            updated_at: new Date().toISOString(),
          },
          { onConflict: 'device_id,track_id' }
        )

      if (upsertError) throw upsertError
    }

    return new Response(JSON.stringify({ status: 'ok', updated: isNewBest }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Server error'
    return new Response(JSON.stringify({ error: message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  }
})
