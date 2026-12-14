import React from 'react';
import PropTypes from 'prop-types';
import { FormattedMessage } from 'react-intl';
import { translate as __ } from 'foremanReact/common/I18n';
import ContentViewIcon from '../../../../scenes/ContentViews/components/ContentViewIcon';
import { truncate, uniq } from '../../../../utils/helpers';

export const ContentViewDescription = ({ cv, versionNumber }) => {
  if (cv.rolling || cv.default) return __('Library');
  return (
    <FormattedMessage
      id={`content-view-${cv.id}-version-${cv.latest_version}`}
      defaultMessage="Version {versionNumber}"
      values={{ versionNumber }}
    />
  );
};

ContentViewDescription.propTypes = {
  cv: PropTypes.shape({
    rolling: PropTypes.bool.isRequired,
    default: PropTypes.bool.isRequired,
    id: PropTypes.number.isRequired,
    latest_version: PropTypes.string.isRequired,
  }).isRequired,
  versionNumber: PropTypes.string,
};

ContentViewDescription.defaultProps = {
  versionNumber: undefined,
};

export const relevantVersionObjFromCv = (cv, env) => { // returns the entire version object
  const versions = cv.versions.filter(version => new Set(version.environment_ids).has(env.id));
  return uniq(versions)?.[0];
};

export const relevantVersionFromCv = (cv, env) =>
    relevantVersionObjFromCv(cv, env)?.version; // returns the version text e.g. "1.0"

// Builds a TypeaheadSelect option (see ContentViewSelect) for a content view in an environment
const getContentViewSelectOption = ({ cv, env, value }) => ({
  value,
  content: truncate(cv.name),
  icon: (
    <ContentViewIcon
      composite={cv.composite}
      rolling={cv.rolling || cv.default}
      size="sm"
    />
  ),
  description: (
    <ContentViewDescription
      cv={cv}
      versionNumber={relevantVersionFromCv(cv, env)}
    />
  ),
});

export default getContentViewSelectOption;
