-- Objective Q1
--  Are there any tables with duplicate or missing NULL values? If so, how would you handle them?

SELECT 'Duplicate usernames' AS integrity_check,
       (SELECT COUNT(*) - COUNT(DISTINCT username) FROM users) AS issues_found
UNION ALL
SELECT 'Duplicate photo URLs',
       (SELECT COUNT(*) - COUNT(DISTINCT image_url) FROM photos)
UNION ALL
SELECT 'Duplicate likes',
       (SELECT COUNT(*) - COUNT(DISTINCT CONCAT_WS(',', user_id, photo_id)) FROM likes)
UNION ALL
SELECT 'Orphaned photos',
       (SELECT COUNT(*) FROM photos WHERE user_id NOT IN (SELECT id FROM users))
UNION ALL
SELECT 'Self-likes (own photo)',
       (SELECT COUNT(*) FROM likes l JOIN photos p ON p.id = l.photo_id
        WHERE p.user_id = l.user_id)
UNION ALL
SELECT 'Self-follows',
       (SELECT COUNT(*) FROM follows WHERE follower_id = followee_id)
UNION ALL
SELECT 'Dead photo timestamps',
       (SELECT CASE WHEN COUNT(DISTINCT created_dat) <= 1 THEN COUNT(*) ELSE 0 END
        FROM photos);
        

-- Objective Q2        
-- What is the distribution of user activity levels across the user base?

WITH user_activity AS (
    SELECT u.id,
           COUNT(DISTINCT p.id)       AS posts,
           COUNT(DISTINCT l.photo_id) AS likes_given,
           COUNT(DISTINCT c.id)       AS comments_made
    FROM users u
    LEFT JOIN photos   p ON p.user_id = u.id
    LEFT JOIN likes    l ON l.user_id = u.id
    LEFT JOIN comments c ON c.user_id = u.id
    GROUP BY u.id
)
SELECT
    CASE WHEN posts = 0             THEN 'A. Inactive (0 posts)'
         WHEN posts BETWEEN 1 AND 2 THEN 'B. Low (1-2)'
         WHEN posts BETWEEN 3 AND 5 THEN 'C. Medium (3-5)'
         ELSE                            'D. High (6+)' END AS segment,
    COUNT(*)                                           AS num_users,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_base,
    SUM(posts)                                         AS total_posts,
    ROUND(AVG(likes_given + comments_made), 1)         AS avg_engagement
FROM user_activity
GROUP BY segment
ORDER BY segment;


-- Objective Q3
-- Calculate the average number of tags per post

SELECT
    ROUND((SELECT COUNT(*) FROM photo_tags) / (SELECT COUNT(*) FROM photos), 4)
        AS overall_avg,
    ROUND((SELECT COUNT(*) FROM photo_tags) / (SELECT COUNT(DISTINCT photo_id) FROM photo_tags), 4)
        AS tagged_avg,
    (SELECT COUNT(DISTINCT photo_id) FROM photo_tags) AS tagged_photo_count,
    (SELECT COUNT(*) FROM photos)                     AS photo_count;


-- Objective Q4 
-- Identify the top users with the highest engagement rates (likes, comments) on their posts and rank them.

WITH post_engagement AS (
    SELECT p.user_id,
           COUNT(DISTINCT p.id)          AS post_count,
           COUNT(DISTINCT l.user_id, l.photo_id) AS like_count,
           COUNT(DISTINCT c.id)          AS comment_count
    FROM photos p
    LEFT JOIN likes    l ON l.photo_id = p.id
    LEFT JOIN comments c ON c.photo_id = p.id
    GROUP BY p.user_id
    HAVING COUNT(DISTINCT p.id) >= 3
)
SELECT u.username AS creator, pe.post_count, pe.like_count, pe.comment_count,
       pe.like_count + pe.comment_count AS combined_engagement,
       ROUND((pe.like_count + pe.comment_count) / pe.post_count, 2)
           AS per_post_avg,
       RANK() OVER (ORDER BY (pe.like_count + pe.comment_count) / pe.post_count DESC)
           AS position
FROM post_engagement pe
JOIN users u ON u.id = pe.user_id
ORDER BY per_post_avg DESC;


-- Objective Q5
-- Which users have the highest number of followers and followings?


SELECT u.id AS user_id, u.username AS user_name,
       (SELECT COUNT(*) FROM follows WHERE followee_id = u.id) AS follower_count,
       (SELECT COUNT(*) FROM follows WHERE follower_id = u.id) AS following_count
FROM users u
ORDER BY follower_count DESC, u.id;


-- Objective Q6
-- Calculate the average engagement rate (likes, comments) per post for each user.


WITH post_engagement AS (
    SELECT p.user_id,
           COUNT(DISTINCT p.id) AS post_count,
           COUNT(DISTINCT l.user_id, l.photo_id) AS like_count,
           COUNT(DISTINCT c.id) AS comment_count
    FROM photos p
    LEFT JOIN likes    l ON l.photo_id = p.id
    LEFT JOIN comments c ON c.photo_id = p.id
    GROUP BY p.user_id
    HAVING COUNT(DISTINCT p.id) >= 3
)
SELECT u.username AS creator, pe.post_count, pe.like_count, pe.comment_count,
       ROUND((pe.like_count + pe.comment_count) / pe.post_count, 2)
           AS engagement_per_post
FROM post_engagement pe
JOIN users u ON u.id = pe.user_id
ORDER BY engagement_per_post DESC;

-- Objective Q7
-- Get the list of users who have never liked any post (users and likes tables)

SELECT u.id AS user_id, u.username AS user_name,
       (SELECT COUNT(*) FROM photos p WHERE p.user_id = u.id) AS post_count,
       CASE WHEN (SELECT COUNT(*) FROM photos p WHERE p.user_id = u.id) > 0
            THEN 'Broadcasting creator' ELSE 'Fully dormant' END AS user_type
FROM users u
WHERE NOT EXISTS (SELECT 1 FROM likes l WHERE l.user_id = u.id)
ORDER BY post_count DESC, u.id;


-- Objective Q8
-- How can you leverage user-generated content (posts, hashtags, photo tags) to create more personalized and engaging ad campaigns?


SELECT
    CASE
        WHEN t.tag_name IN ('smile','happy','fun','lol','cute')              THEN 'Lifestyle'
        WHEN t.tag_name IN ('beach','sunset','sunrise','landscape','nature') THEN 'Travel & Outdoors'
        WHEN t.tag_name IN ('food','foodie','delicious','yummy')             THEN 'Food'
        WHEN t.tag_name IN ('fashion','style','beauty','hair','makeup')      THEN 'Fashion & Beauty'
        ELSE 'Other'
    END                              AS category,
    COUNT(DISTINCT pt.photo_id)      AS photo_count,
    COUNT(DISTINCT p.user_id)        AS audience_size,
    ROUND(AVG(
        (SELECT COUNT(*) FROM likes l WHERE l.photo_id = pt.photo_id)
    ), 2)                            AS avg_like_count
FROM photo_tags pt
JOIN tags   t ON t.id = pt.tag_id
JOIN photos p ON p.id = pt.photo_id
GROUP BY category
ORDER BY photo_count DESC;


-- Objective Q9
-- Are there any correlations between user activity levels and specific content types (e.g., photos, videos, reels)?
--  How can this information guide content creation and curation strategies?

WITH tag_totals AS (
    SELECT photo_id, COUNT(*) AS ntags FROM photo_tags GROUP BY photo_id
),
like_totals AS (
    SELECT photo_id, COUNT(*) AS likes FROM likes GROUP BY photo_id
),
comment_totals AS (
    SELECT photo_id, COUNT(*) AS comments FROM comments GROUP BY photo_id
),
combined AS (
    SELECT p.id,
           COALESCE(tt.ntags, 0)    AS ntags,
           COALESCE(lt.likes, 0)    AS likes,
           COALESCE(ct.comments, 0) AS comments
    FROM photos p
    LEFT JOIN tag_totals     tt ON tt.photo_id = p.id
    LEFT JOIN like_totals    lt ON lt.photo_id = p.id
    LEFT JOIN comment_totals ct ON ct.photo_id = p.id
)
SELECT ntags AS tag_bucket, COUNT(*) AS photo_count,
       ROUND(AVG(likes), 2)    AS avg_like_count,
       ROUND(AVG(comments), 2) AS avg_comment_count
FROM combined
GROUP BY ntags
ORDER BY ntags;

-- Objective Q10
-- Calculate the total number of likes, comments, and photo tags for each user.

WITH engagement AS (
    SELECT u.id, u.username AS user_name,
           COUNT(DISTINCT l.user_id, l.photo_id) AS total_likes,
           COUNT(DISTINCT c.id) AS total_comments
    FROM users u
    LEFT JOIN photos   p ON p.user_id  = u.id
    LEFT JOIN likes    l ON l.photo_id = p.id
    LEFT JOIN comments c ON c.photo_id = p.id
    GROUP BY u.id, u.username
)
SELECT user_name, total_likes, total_comments,
       total_likes + total_comments AS overall_engagement,
       RANK() OVER (ORDER BY total_likes + total_comments DESC)
           AS position
FROM engagement
ORDER BY overall_engagement DESC;

-- Objective Q11
-- Rank users based on their total engagement (likes, comments, shares) over a month.

WITH engagement AS (
    SELECT u.id, u.username AS user_name,
           COUNT(DISTINCT l.user_id, l.photo_id) AS total_likes,
           COUNT(DISTINCT c.id) AS total_comments
    FROM users u
    LEFT JOIN photos   p ON p.user_id  = u.id
    LEFT JOIN likes    l ON l.photo_id = p.id
    LEFT JOIN comments c ON c.photo_id = p.id
    GROUP BY u.id, u.username
)
SELECT user_name, total_likes, total_comments,
       total_likes + total_comments AS overall_engagement,
       RANK() OVER (ORDER BY total_likes + total_comments DESC)
           AS position
FROM engagement
ORDER BY overall_engagement DESC;

-- Objective Q12
-- Retrieve the hashtags that have been used in posts with the highest average number of likes. 
-- Use a CTE to calculate the average likes for each hashtag first.

WITH per_photo_likes AS (
    SELECT p.id AS photo_id,
           COUNT(DISTINCT l.user_id, l.photo_id) AS likes
    FROM photos p
    LEFT JOIN likes l ON l.photo_id = p.id
    GROUP BY p.id
)
SELECT t.tag_name AS hashtag,
       COUNT(DISTINCT pt.photo_id) AS usage_count,
       SUM(ppl.likes)              AS like_total,
       ROUND(AVG(ppl.likes), 2)    AS like_avg
FROM tags t
JOIN photo_tags      pt  ON pt.tag_id   = t.id
JOIN per_photo_likes ppl ON ppl.photo_id = pt.photo_id
GROUP BY t.id, t.tag_name
ORDER BY like_avg DESC;

-- Objective Q13
-- Retrieve the users who have started following someone after being followed by that person

SELECT u1.username AS user_a,
       u2.username AS user_b
FROM follows f1
JOIN follows f2 ON f1.follower_id = f2.followee_id
               AND f1.followee_id = f2.follower_id
JOIN users u1 ON u1.id = f1.follower_id
JOIN users u2 ON u2.id = f1.followee_id
WHERE f1.follower_id < f1.followee_id;

-- The question asks who followed someone back after being followed first, which needs timestamps that actually tell you who 
-- moved first. Since every follow shares the same timestamp, that ordering is impossible. What we can answer is the next best 
-- thing: which users have a mutual follow relationship. That's 2,926 pairs out of 7,623 total follows, meaning a significant
-- chunk of the network is reciprocal.Acknowledging what the data can't tell you is just as important as showing what it can.

-- Subjective Q1
-- Based on user engagement and activity levels, which users would you consider the most loyal or valuable? 
-- How would you reward or incentivize these users?

SELECT u.username AS user_name,
       (SELECT COUNT(*) FROM photos   p WHERE p.user_id = u.id) AS post_count,
       (SELECT COUNT(*) FROM likes    l WHERE l.user_id = u.id) AS likes_outgoing,
       (SELECT COUNT(*) FROM comments c WHERE c.user_id = u.id) AS comments_outgoing,
       (SELECT COUNT(*) FROM likes l
        JOIN photos p ON l.photo_id = p.id
        WHERE p.user_id = u.id)                                 AS likes_incoming
FROM users u
WHERE EXISTS (SELECT 1 FROM photos p WHERE p.user_id = u.id)
  AND EXISTS (SELECT 1 FROM likes  l WHERE l.user_id = u.id)
ORDER BY likes_outgoing DESC, likes_incoming DESC;

-- Subjective Q2
-- For inactive users, what strategies would you recommend to re-engage them and encourage them to start posting or engaging again?

SELECT
    CASE WHEN EXISTS (SELECT 1 FROM likes l WHERE l.user_id = u.id)
         THEN 'Active lurker' ELSE 'Fully dormant' END AS user_category,
    COUNT(*) AS user_count,
    ROUND(AVG((SELECT COUNT(*) FROM likes l WHERE l.user_id = u.id)), 1)
        AS avg_likes_outgoing
FROM users u
WHERE NOT EXISTS (SELECT 1 FROM photos p WHERE p.user_id = u.id)
GROUP BY user_category;

-- Subjective Q3
-- Which hashtags or content topics have the highest engagement rates? How can this information guide content strategy and ad campaigns?

WITH photo_engagement AS (
    SELECT p.id AS photo_id,
        (SELECT COUNT(*) FROM likes    l WHERE l.photo_id = p.id) AS likes,
        (SELECT COUNT(*) FROM comments c WHERE c.photo_id = p.id) AS comments
    FROM photos p
)
SELECT
    CASE
        WHEN t.tag_name IN ('smile','happy','fun','lol','cute')              THEN 'Lifestyle'
        WHEN t.tag_name IN ('beach','sunset','sunrise','landscape','nature') THEN 'Travel & Outdoors'
        WHEN t.tag_name IN ('food','foodie','delicious')                     THEN 'Food'
        WHEN t.tag_name IN ('fashion','style','beauty','hair')               THEN 'Fashion & Beauty'
        ELSE 'Other'
    END                                          AS theme,
    COUNT(DISTINCT pt.photo_id)                  AS photo_count,
    ROUND(AVG(pe.likes), 2)                      AS avg_like_count,
    ROUND(AVG(pe.comments), 2)                   AS avg_comment_count,
    ROUND(AVG(pe.likes + pe.comments), 2)        AS avg_combined
FROM photo_tags pt
JOIN tags             t  ON t.id        = pt.tag_id
JOIN photo_engagement pe ON pe.photo_id = pt.photo_id
GROUP BY theme
ORDER BY avg_combined DESC;

-- Subjective Q4
-- Are there any patterns or trends in user engagement based on demographics (age, location, gender) or posting times?
--  How can these insights inform targeted marketing campaigns?

SELECT DATE_FORMAT(created_at, '%Y-%m') AS signup_month,
       COUNT(*) AS signups
FROM users
GROUP BY signup_month
ORDER BY signup_month;

-- Subjective Q5
-- Based on follower counts and engagement rates, which users would be ideal candidates for influencer
 -- marketing campaigns? How would you approach and collaborate with these influencers?

SELECT u.username AS user_name,
       COUNT(DISTINCT p.id)                                      AS post_count,
       (SELECT COUNT(*) FROM likes    l WHERE l.user_id = u.id)  AS likes_outgoing,
       (SELECT COUNT(*) FROM comments c WHERE c.user_id = u.id)  AS comments_outgoing,
       (SELECT COUNT(*) FROM likes l
        JOIN photos p2 ON l.photo_id = p2.id
        WHERE p2.user_id = u.id
          AND l.user_id NOT IN (SELECT user_id FROM likes
                                GROUP BY user_id
                                HAVING COUNT(*) = (SELECT COUNT(*) FROM photos))
       )                                                         AS organic_likes
FROM users u
JOIN photos p ON p.user_id = u.id
GROUP BY u.id, u.username
HAVING COUNT(DISTINCT p.id) >= 4
   AND (SELECT COUNT(*) FROM likes l WHERE l.user_id = u.id) >= 80
ORDER BY organic_likes DESC;


-- Subjective Q6
-- If data on ad campaigns (impressions, clicks, conversions) is available, how would you measure their effectiveness 
-- and optimize future campaigns?

-- Tables that would need to exist
-- ad_campaigns   (campaign_id, name, budget, start_date, end_date)
-- ad_impressions (impression_id, campaign_id, user_id, served_at)
-- ad_clicks      (click_id, impression_id, clicked_at)
-- ad_conversions (conversion_id, click_id, converted_at, value)

-- Core measurement once those exist:
-- SELECT c.name,
--        COUNT(DISTINCT i.impression_id) AS impressions,
--        COUNT(DISTINCT k.click_id)      AS clicks,
--        ROUND(100.0 * COUNT(DISTINCT k.click_id)
--              / COUNT(DISTINCT i.impression_id), 2) AS ctr_pct
-- FROM ad_campaigns c ... GROUP BY c.name;



-- Subjective Q7
-- Based on user behavior and engagement data, how would you segment the user base for targeted marketing 
-- campaigns or personalized recommendations?

WITH user_profile AS (
    SELECT u.id,
           COUNT(DISTINCT p.id)       AS posts,
           COUNT(DISTINCT l.photo_id) AS likes_given,
           COUNT(DISTINCT c.id)       AS comments_made
    FROM users u
    LEFT JOIN photos   p ON p.user_id = u.id
    LEFT JOIN likes    l ON l.user_id = u.id
    LEFT JOIN comments c ON c.user_id = u.id
    GROUP BY u.id
)
SELECT
    CASE
        WHEN posts >= 6                           THEN 'Broadcasters'
        WHEN posts BETWEEN 3 AND 5                THEN 'Balanced contributors'
        WHEN posts BETWEEN 1 AND 2                THEN 'Casual creators'
        WHEN posts = 0 AND likes_given > 0        THEN 'Super-engagers'
        ELSE                                           'Dormant'
    END                              AS behaviour_group,
    COUNT(*)                         AS user_count,
    SUM(posts)                       AS post_total,
    ROUND(AVG(likes_given), 1)       AS avg_likes_outgoing,
    ROUND(AVG(comments_made), 1)     AS avg_comments_outgoing
FROM user_profile
GROUP BY behaviour_group
ORDER BY user_count DESC;

-- Subjective Q8
-- How can you use user activity data to identify potential brand ambassadors or advocates who could help promote 
-- Instagram's initiatives or events?

SELECT u.username AS user_name,
       (SELECT COUNT(*) FROM photos   p WHERE p.user_id = u.id) AS post_count,
       (SELECT COUNT(*) FROM likes    l WHERE l.user_id = u.id) AS likes_outgoing,
       (SELECT COUNT(*) FROM comments c WHERE c.user_id = u.id) AS comments_outgoing,
       (SELECT COUNT(*) FROM likes l
        JOIN photos p ON l.photo_id = p.id
        WHERE p.user_id = u.id)                                 AS likes_incoming,
       ROUND(
           (SELECT COUNT(*) FROM likes l WHERE l.user_id = u.id) /
           NULLIF((SELECT COUNT(*) FROM likes l
                   JOIN photos p ON l.photo_id = p.id
                   WHERE p.user_id = u.id), 0)
       , 2)                                                     AS give_receive_ratio
FROM users u
WHERE (SELECT COUNT(*) FROM photos p WHERE p.user_id = u.id) >= 4
  AND (SELECT COUNT(*) FROM likes  l WHERE l.user_id = u.id) >= 80
ORDER BY likes_incoming DESC;

-- Subjective Q9
-- How would you approach this problem, if the objective and subjective questions weren't given?


-- Subjective Q10
-- Assuming there's a "User_Interactions" table tracking user engagements, how can you update the "Engagement_Type"
--  column to change all instances of "Like" to "Heart" to align with Instagram's terminology?

CREATE TABLE IF NOT EXISTS User_Interactions (
    interaction_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT,
    Engagement_Type VARCHAR(20)
);

INSERT INTO User_Interactions (user_id, Engagement_Type) VALUES
    (1,'Like'), (2,'Comment'), (3,'Like'), (4,'Share'), (5,'Like');

SELECT Engagement_Type, COUNT(*) AS row_count
FROM User_Interactions GROUP BY Engagement_Type;

SELECT COUNT(*) AS rows_to_update
FROM User_Interactions WHERE Engagement_Type = 'Like';

UPDATE User_Interactions
SET    Engagement_Type = 'Heart'
WHERE  Engagement_Type = 'Like';

SELECT Engagement_Type, COUNT(*) AS row_count
FROM User_Interactions GROUP BY Engagement_Type;







