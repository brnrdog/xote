// The weather behind the landing page's async example: the cities, the
// request to Open-Meteo, formatting, and the city picker. The code sample
// shown on the page uses this module without showing it.
type city = {name: string, lat: float, lng: float}

// A reading carries its city, so a reading kept on screen while the next
// one loads keeps its own name.
type reading = {city: string, temperature: float, windspeed: float, sky: string}

// The city the demo opens on.
let newYork = {name: "New York", lat: 40.7128, lng: -74.006}

// One or two per continent, in alphabetical order.
let cities = [
  {name: "Amsterdam", lat: 52.3676, lng: 4.9041},
  {name: "Cape Town", lat: -33.9249, lng: 18.4241},
  {name: "London", lat: 51.5074, lng: -0.1278},
  newYork,
  {name: "São Paulo", lat: -23.5505, lng: -46.6333},
  {name: "Seoul", lat: 37.5665, lng: 126.978},
  {name: "Sydney", lat: -33.8688, lng: 151.2093},
  {name: "Tokyo", lat: 35.6762, lng: 139.6503},
]

// The part of Open-Meteo's response the demo reads.
type current = {temperature: float, windspeed: float, weathercode: int}
type forecast = {current_weather: current}
type response

@val external fetch: string => promise<response> = "fetch"
@get external ok: response => bool = "ok"
@send external json: response => promise<forecast> = "json"

// What a WMO weather code (Open-Meteo's `weathercode`) means, in words.
let describe = (code: int) =>
  switch code {
  | 0 => "Clear sky"
  | 1 => "Mainly clear"
  | 2 => "Partly cloudy"
  | 3 => "Overcast"
  | 45 | 48 => "Fog"
  | 51 | 53 | 55 => "Drizzle"
  | 56 | 57 => "Freezing drizzle"
  | 61 | 63 => "Rain"
  | 65 => "Heavy rain"
  | 66 | 67 => "Freezing rain"
  | 71 | 73 | 75 | 77 => "Snow"
  | 80 | 81 | 82 => "Rain showers"
  | 85 | 86 => "Snow showers"
  | 95 => "Thunderstorm"
  | 96 | 99 => "Thunderstorm with hail"
  | _ => "Unknown"
  }

let request = async (city: city) => {
  let url =
    "https://api.open-meteo.com/v1/forecast" ++
    "?latitude=" ++
    Float.toString(city.lat) ++
    "&longitude=" ++
    Float.toString(city.lng) ++ "&current_weather=true"
  let response = await fetch(url)
  if !ok(response) {
    throw(Failure("Open-Meteo answered with an error"))
  }
  let {current_weather: {temperature, windspeed, weathercode}} = await json(response)
  {city: city.name, temperature, windspeed, sky: describe(weathercode)}
}

// Open-Meteo often answers in a few milliseconds, too fast to see the
// loading state. Every reading takes at least this long (in ms), picked
// at random so it feels like a real network.
let minDelay = 600
let maxDelay = 1400

let wait = (ms: int): promise<unit> =>
  Promise.make((resolve, _) => {
    let _ = setTimeout(() => resolve(), ms)
  })

// The request and the wait run side by side. A failure waits too, so the
// error shows after a believable delay rather than at once.
let get = async (city: city) => {
  let delay = wait(Math.Int.random(minDelay, maxDelay))
  let outcome =
    request(city)
    ->Promise.thenResolve(reading => Ok(reading))
    ->Promise.catch(error => Promise.resolve(Error(error)))
  await delay
  switch await outcome {
  | Ok(reading) => reading
  | Error(error) => throw(error)
  }
}

let summary = (reading: reading) =>
  Float.toFixed(reading.temperature, ~digits=1) ++ " °C · " ++ reading.sky
let details = (reading: reading) =>
  reading.city ++ " · Wind " ++ Float.toFixed(reading.windspeed, ~digits=0) ++ " km/h"

module Picker = {
  @xote.component
  let make = (~city: Signal.t<city>) =>
    <div class="demo-row demo-cities">
      {cities
      ->Array.map(option =>
        <button
          type_="button"
          class={Signal.get(city) == option ? "demo-chip active" : "demo-chip"}
          onClick={_ => Signal.set(city, option)}>
          {option.name}
        </button>
      )
      ->View.fragment}
    </div>
}
